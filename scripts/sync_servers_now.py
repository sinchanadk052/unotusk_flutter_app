import asyncio
import os
import sys

# Add project root to sys.path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from apps.api.src.db.session import AsyncSessionLocal
from apps.api.src.services.server_sync_service import ServerSyncService


async def main():
    print("Connecting to Control Plane database...")
    async with AsyncSessionLocal() as session:
        synced = await ServerSyncService.sync_all_servers(session)
        print(f"Successfully synchronized {len(synced)} projects:")
        for p in synced:
            print(f"  - [{p.status.value}] {p.name} (slug: {p.slug}, port: {p.port}, id: {p.id})")


if __name__ == "__main__":
    asyncio.run(main())
