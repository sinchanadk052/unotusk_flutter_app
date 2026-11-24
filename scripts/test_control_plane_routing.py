import json
import urllib.parse
import urllib.request


def test_routing():
    # 1. Login
    login_req = urllib.request.Request(
        "http://localhost:28000/api/v1/auth/login",
        data=json.dumps({"email": "lead@acme.com", "password": "password123"}).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(login_req) as r:
        login_data = json.loads(r.read().decode("utf-8"))

    token = login_data["access_token"]
    print("Login successful! Token acquired.")

    # 2. List Projects
    proj_req = urllib.request.Request(
        "http://localhost:28000/api/v1/projects",
        headers={"Authorization": f"Bearer {token}"},
    )
    with urllib.request.urlopen(proj_req) as r:
        projects = json.loads(r.read().decode("utf-8"))

    print(f"Projects returned by Control Plane: {len(projects)}")
    for p in projects:
        print(f"  - {p['name']} (slug: {p['slug']}, port: {p.get('port')}, status: {p.get('status')})")

    # 3. Test Ask on Swastha Yoga, Benchmarks, Swastha Yoga.git, Benchmarks.git, etc.
    test_queries = [
        "Swastha Yoga",
        "Benchmarks",
        "Swastha Yoga.git",
        "Benchmarks.git",
        "restaurant",
        "qr-code",
        "vitry",
        "deployflow",
        "expense-manager",
        "unotusk",
    ]

    print("\nTesting /ask routing across all projects:")
    all_passed = True
    for ref in test_queries:
        encoded_ref = urllib.parse.quote(ref)
        url = f"http://localhost:28000/api/v1/projects/{encoded_ref}/ask"
        ask_req = urllib.request.Request(
            url,
            data=json.dumps({"question": "hi", "thinking_tier": "hot"}).encode("utf-8"),
            headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
        )
        try:
            with urllib.request.urlopen(ask_req, timeout=15) as r:
                res = json.loads(r.read().decode("utf-8"))
                ans = res.get("content", "")[:60].replace("\n", " ")
                proxied = r.headers.get("X-Data-Plane-Proxied")
                port = r.headers.get("X-Data-Plane-Target-Port")
                print(f"  [PASS] '{ref}' -> Proxied={proxied} (port {port}) | Resp: {ans}...")
        except Exception as e:
            all_passed = False
            if hasattr(e, "read"):
                err = e.read().decode("utf-8")
                print(f"  [FAIL] '{ref}' -> HTTP {e.code}: {err}")
            else:
                print(f"  [FAIL] '{ref}' -> {e}")

    if all_passed:
        print("\nALL 10 ROUTING CHECKS PASSED PERFECTLY!")


if __name__ == "__main__":
    test_routing()
