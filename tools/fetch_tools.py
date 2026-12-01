import io, os, sys, urllib.request, zipfile, json, shutil

ROOT = r"D:\code\snake\tools"
os.makedirs(ROOT, exist_ok=True)

def fetch(url, dest):
    print("FETCH", url)
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read()
    with open(dest, "wb") as f:
        f.write(data)
    print("SAVED", dest, len(data))
    return data

def extract_zip(data, target, strip_prefix=True):
    os.makedirs(target, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        names = z.namelist()
        top = names[0].split('/')[0] if names else ''
        for n in names:
            if n.endswith('/'):
                continue
            rel = n.split('/', 1)[1] if strip_prefix and '/' in n else n
            if not rel:
                continue
            out = os.path.join(target, rel)
            os.makedirs(os.path.dirname(out), exist_ok=True)
            with z.open(n) as src, open(out, 'wb') as dst:
                shutil.copyfileobj(src, dst)
    print("EXTRACTED", target)

# 1) Blender skill pack (94 playbooks)
if not os.path.exists(os.path.join(ROOT, "skills", "blender-skills", "README.md")):
    d = fetch("https://codeload.github.com/arjun988/blender-skills/zip/refs/heads/main", os.path.join(ROOT, "blender-skills.zip"))
    extract_zip(d, os.path.join(ROOT, "skills", "blender-skills"))
else:
    print("SKIP skills already present")

# 2) Blender MCP
if not os.path.exists(os.path.join(ROOT, "blender-mcp", "README.md")):
    d = fetch("https://codeload.github.com/ahujasid/blender-mcp/zip/refs/heads/main", os.path.join(ROOT, "blender-mcp.zip"))
    extract_zip(d, os.path.join(ROOT, "blender-mcp"))
else:
    print("SKIP mcp already present")

# 3) cc-blender-skill (professional skill set) - maybe large, but useful
if not os.path.exists(os.path.join(ROOT, "skills", "cc-blender-skill", "README.md")):
    d = fetch("https://codeload.github.com/RobLe3/cc-blender-skill/zip/refs/heads/main", os.path.join(ROOT, "cc-blender-skill.zip"))
    extract_zip(d, os.path.join(ROOT, "skills", "cc-blender-skill"))
else:
    print("SKIP cc skill already present")

print("DONE")
