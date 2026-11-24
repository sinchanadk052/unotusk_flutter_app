import json
import logging
import os
import pathlib
import re
import urllib.parse
import uuid
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from apps.api.src.config.settings import settings
from apps.api.src.core.federation import derive_canonical_project_id
from apps.api.src.models.enums import (
    IntegrationProvider,
    IntegrationStatus,
    MembershipRole,
    ProjectStatus,
)
from apps.api.src.models.integration import Integration
from apps.api.src.models.membership import (
    OrganizationMembership,
    ProjectMembership,
)
from apps.api.src.models.organization import Organization
from apps.api.src.models.project import Project
from apps.api.src.models.repository import Repository
from apps.api.src.models.user import User

logger = logging.getLogger("unotusk.server_sync")


def slugify(value: str) -> str:
    cleaned = re.sub(r"[^\w\s-]", "", value).strip().lower()
    return re.sub(r"[-\s]+", "-", cleaned)


class ServerSyncService:
    @staticmethod
    def _get_candidate_unotusk_dirs() -> list[pathlib.Path]:
        """Returns candidate directories where ~/.unotusk/servers might exist."""
        dirs: list[pathlib.Path] = []
        # Host user profile if known or home dir
        for p in (
            os.path.expanduser("~/.unotusk/servers"),
            os.getenv("USERPROFILE", "") + "/.unotusk/servers",
            os.getenv("HOME", "") + "/.unotusk/servers",
            "/root/.unotusk/servers",
            "C:/Users/dhanush/.unotusk/servers",
        ):
            if p and p.strip():
                try:
                    path = pathlib.Path(p.strip())
                    if path.is_dir() and path not in dirs:
                        dirs.append(path)
                except Exception:
                    pass
        return dirs

    @classmethod
    def discover_active_servers(cls) -> list[dict[str, Any]]:
        """
        Discovers all active data plane servers by inspecting:
        1. Docker daemon running containers with exposed API ports (28100-28999).
        2. Local ~/.unotusk/servers metadata and .env definitions.
        """
        discovered: dict[int, dict[str, Any]] = {}

        # 1. Inspect Docker containers if docker daemon is accessible
        try:
            import docker
            client = docker.from_env()
            for container in client.containers.list():
                c_name = container.name
                if "-api" not in c_name or c_name == "unotusk-api":
                    continue

                envs = dict(
                    e.split("=", 1)
                    for e in container.attrs.get("Config", {}).get("Env", [])
                    if "=" in e
                )
                ports_dict = container.attrs.get("NetworkSettings", {}).get("Ports", {}) or {}
                
                host_port: int | None = None
                for container_port_spec, bindings in ports_dict.items():
                    if bindings:
                        for b in bindings:
                            p_str = b.get("HostPort")
                            if p_str and p_str.isdigit():
                                port_val = int(p_str)
                                if 28100 <= port_val <= 28999:
                                    host_port = port_val
                                    break
                    if host_port is not None:
                        break

                if host_port is None:
                    env_p = envs.get("SERVER_PORT") or envs.get("PORT")
                    if env_p and env_p.isdigit():
                        host_port = int(env_p)

                if host_port is None or host_port == settings.PORT or host_port == 28000:
                    continue

                slug = envs.get("DATA_PLANE_PROJECT_SLUG")
                if not slug:
                    # Derivation from container name e.g. swastha-yoga-api-1 -> swastha-yoga
                    slug = c_name.split("-api")[0].strip()

                repo_url = envs.get("TARGET_REPO_URL") or None
                raw_name = slug.replace("-", " ").title()

                discovered[host_port] = {
                    "name": raw_name,
                    "slug": slug,
                    "port": host_port,
                    "repo_url": repo_url,
                    "state": "running",
                    "source": "docker",
                }
        except Exception as e:
            logger.debug("Docker container inspection skipped: %s", e)

        # 2. Inspect ~/.unotusk/servers metadata directories
        for s_dir in cls._get_candidate_unotusk_dirs():
            try:
                for entry in s_dir.iterdir():
                    if not entry.is_dir():
                        continue

                    meta_file = entry / "metadata.json"
                    env_file = entry / ".env"
                    
                    port = None
                    name = entry.name
                    slug = slugify(name)
                    repo_url = None
                    state = "running"

                    if meta_file.is_file():
                        try:
                            with open(meta_file, encoding="utf-8") as f:
                                meta = json.load(f)
                                name = meta.get("name") or name
                                port = meta.get("apiPort")
                                state = meta.get("lastKnownState") or "running"
                        except Exception:
                            pass

                    if env_file.is_file():
                        try:
                            with open(env_file, encoding="utf-8", errors="ignore") as f:
                                for line in f:
                                    line = line.strip()
                                    if line.startswith("TARGET_REPO_URL="):
                                        repo_url = line.split("=", 1)[1].strip()
                                    elif line.startswith("PORT=") and port is None:
                                        p_val = line.split("=", 1)[1].strip()
                                        if p_val.isdigit():
                                            port = int(p_val)
                                    elif line.startswith("DATA_PLANE_PROJECT_SLUG="):
                                        slug = line.split("=", 1)[1].strip()
                        except Exception:
                            pass

                    if port and port != 28000 and 28100 <= port <= 28999:
                        if port in discovered:
                            # Prefer metadata name and repo_url if found
                            if name:
                                discovered[port]["name"] = name
                            if repo_url:
                                discovered[port]["repo_url"] = repo_url
                        else:
                            discovered[port] = {
                                "name": name,
                                "slug": slug,
                                "port": port,
                                "repo_url": repo_url,
                                "state": state,
                                "source": "filesystem",
                            }
            except Exception as e:
                logger.debug("Filesystem server directory scan skipped: %s", e)

        return list(discovered.values())

    @classmethod
    async def sync_all_servers(
        cls,
        session: AsyncSession,
        target_org_id: uuid.UUID | None = None,
    ) -> list[Project]:
        """
        Synchronizes all discovered data plane servers into the Control Plane database.
        Ensures projects, memberships, integrations, and repositories are fully populated.
        """
        servers = cls.discover_active_servers()
        if not servers:
            return []

        # 1. Resolve target organization
        org = None
        if target_org_id:
            org = await session.get(Organization, target_org_id)
        if org is None:
            # Query Acme Corporation or first organization
            res = await session.execute(
                select(Organization).where(Organization.name.ilike("Acme Corporation")).limit(1)
            )
            org = res.scalar_one_or_none()
            if org is None:
                org = (await session.execute(select(Organization).limit(1))).scalar_one_or_none()

        if org is None:
            # Create default Acme Corporation organization
            org = Organization(
                id=uuid.UUID("bd3527ee-135f-40c1-87d5-b5a597fe8369"),
                name="Acme Corporation",
                slug="acme-corporation",
            )
            session.add(org)
            await session.flush()

        organization_id = org.id

        # 2. Resolve all admin/lead users for membership assignment
        users_res = await session.execute(
            select(User).where(
                User.email.in_(["lead@acme.com", "admin@acme.com", "dev@acme.com"])
            )
        )
        users = list(users_res.scalars().all())
        if not users:
            all_users = (await session.execute(select(User).limit(5))).scalars().all()
            users = list(all_users)

        # Ensure users belong to the organization
        for u in users:
            org_m_res = await session.execute(
                select(OrganizationMembership).where(
                    OrganizationMembership.organization_id == organization_id,
                    OrganizationMembership.user_id == u.id,
                )
            )
            if org_m_res.scalar_one_or_none() is None:
                session.add(
                    OrganizationMembership(
                        organization_id=organization_id,
                        user_id=u.id,
                        role=MembershipRole.ADMIN,
                    )
                )
        await session.flush()

        # 3. Query existing projects in the organization
        proj_q = (
            select(Project)
            .options(selectinload(Project.repositories))
            .where(Project.organization_id == organization_id)
        )
        existing_projects = list((await session.execute(proj_q)).scalars().all())
        existing_by_port = {p.port: p for p in existing_projects if p.port is not None}
        existing_by_slug = {p.slug.lower(): p for p in existing_projects}
        existing_by_name = {p.name.lower(): p for p in existing_projects}

        synced_projects: list[Project] = []

        for s in servers:
            name = s["name"]
            slug = s["slug"]
            port = s["port"]
            repo_url = s.get("repo_url")
            is_running = s.get("state", "running").lower() in ("running", "active", "degraded")
            target_status = ProjectStatus.READY if is_running else ProjectStatus.STOPPED

            proj = (
                existing_by_port.get(port)
                or existing_by_slug.get(slug.lower())
                or existing_by_name.get(name.lower())
            )

            if proj is not None:
                proj.name = name
                proj.slug = slug
                proj.port = port
                proj.status = target_status
            else:
                canonical_id = derive_canonical_project_id(org.slug or "acme", slug)
                proj = Project(
                    id=canonical_id,
                    organization_id=organization_id,
                    name=name,
                    slug=slug,
                    status=target_status,
                    port=port,
                )
                session.add(proj)
                await session.flush()
                existing_by_port[port] = proj
                existing_by_slug[slug.lower()] = proj
                existing_by_name[name.lower()] = proj

            synced_projects.append(proj)

            # Ensure all users have ProjectMembership
            for u in users:
                pm_res = await session.execute(
                    select(ProjectMembership).where(
                        ProjectMembership.project_id == proj.id,
                        ProjectMembership.user_id == u.id,
                    )
                )
                if pm_res.scalar_one_or_none() is None:
                    session.add(
                        ProjectMembership(
                            project_id=proj.id,
                            user_id=u.id,
                            role=MembershipRole.ADMIN,
                        )
                    )

            # Ensure Integration exists
            integ_res = await session.execute(
                select(Integration).where(
                    Integration.project_id == proj.id,
                    Integration.provider == IntegrationProvider.GITHUB,
                )
            )
            integ = integ_res.scalar_one_or_none()
            if integ is None:
                integ = Integration(
                    project_id=proj.id,
                    provider=IntegrationProvider.GITHUB,
                    status=IntegrationStatus.CONNECTED if is_running else IntegrationStatus.PENDING,
                    metadata={},
                )
                session.add(integ)
                await session.flush()

            # Ensure Repository exists
            if repo_url and repo_url.strip():
                clean_url = repo_url.strip()
                path_parts = urllib.parse.urlparse(clean_url).path.strip("/").split("/")
                if len(path_parts) >= 2:
                    repo_owner = path_parts[-2]
                    repo_raw_name = path_parts[-1]
                    if repo_raw_name.endswith(".git"):
                        repo_clean_name = repo_raw_name[:-4]
                    else:
                        repo_clean_name = repo_raw_name
                else:
                    repo_owner = "default"
                    repo_clean_name = name

                full_name = f"{repo_owner}/{repo_clean_name}"
                repo_res = await session.execute(
                    select(Repository).where(Repository.project_id == proj.id)
                )
                repo = repo_res.scalar_one_or_none()
                if repo is None:
                    repo = Repository(
                        project_id=proj.id,
                        integration_id=integ.id,
                        provider=IntegrationProvider.GITHUB,
                        external_id=f"{repo_owner}_{repo_clean_name}",
                        owner=repo_owner,
                        name=repo_clean_name,
                        full_name=full_name,
                        default_branch="main",
                        url=clean_url,
                        is_private=False,
                    )
                    session.add(repo)
                else:
                    repo.url = clean_url
                    repo.name = repo_clean_name
                    repo.full_name = full_name

        await session.commit()
        logger.info("ServerSyncService: Synced %d active project servers successfully.", len(synced_projects))
        return synced_projects

    @classmethod
    async def sync_and_resolve(
        cls,
        session: AsyncSession,
        query_ref: str,
    ) -> uuid.UUID | None:
        """
        Runs synchronization and attempts to resolve query_ref immediately.
        """
        await cls.sync_all_servers(session)
        clean = query_ref.strip()
        if clean.lower().endswith(".git"):
            clean = clean[:-4]
        clean_slug = slugify(clean)

        res = await session.execute(
            select(Project.id).where(
                (Project.slug == clean.lower())
                | (Project.slug == clean_slug)
                | (Project.name.ilike(clean))
                | (Project.name.ilike(f"%{clean}%"))
            ).limit(1)
        )
        return res.scalar_one_or_none()
