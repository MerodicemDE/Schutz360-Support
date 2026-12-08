#!/usr/bin/env python3
"""Apply Schutz360 server defaults and visual branding before compiling."""
import base64, hashlib, io, json, os, re, urllib.request
from pathlib import Path
from PIL import Image, ImageOps

root = Path(__file__).resolve().parents[2]
os.chdir(root)
host, key = os.environ["SCHUTZ_HOST"].strip(), os.environ["SCHUTZ_KEY"].strip()
if host != "support.schutz360.de" or len(base64.b64decode(key, validate=True)) != 32:
    raise SystemExit("Invalid or missing server configuration")
logo_path = root / "branding/Schutz360_Logo_600.png"
expected = "5835ee0377af90db536ceb35f643354c6360ea0d1a8d249a644328a2e0ac7671"
if logo_path.exists():
    raw = logo_path.read_bytes()
else:
    raw = None
    for url in ("https://support.schutz360.de/logo.png", "https://schutz360.de/wp-content/uploads/2024/03/Schutz360_Logo_600.png"):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Schutz360 build/1.0"})
            with urllib.request.urlopen(req, timeout=30) as resp:
                candidate = resp.read(8 * 1024 * 1024 + 1)
            if hashlib.sha256(candidate).hexdigest() == expected:
                raw = candidate
                break
        except Exception as e:
            print("Logo source unavailable:", type(e).__name__)
    if raw is None:
        raise SystemExit("Upload the original logo to branding/Schutz360_Logo_600.png; no matching PNG found")
if len(raw) > 8 * 1024 * 1024 or hashlib.sha256(raw).hexdigest() != expected:
    raise SystemExit("Logo SHA256 mismatch")
digest = expected
Image.MAX_IMAGE_PIXELS = 16_000_000
with Image.open(io.BytesIO(raw)) as im:
    if im.format != "PNG":
        raise SystemExit("Expected PNG logo")
    im.load()
    logo = im.convert("RGBA")
if not logo.getbbox():
    raise SystemExit("Empty logo")
logo = logo.crop(logo.getbbox())
logo_path.parent.mkdir(exist_ok=True)
logo_path.write_bytes(raw)
print("Schutz360 logo SHA256:", digest)

def square(size, opaque=False):
    bg = Image.new("RGBA", (size, size), (255,255,255,255) if opaque else (0,0,0,0))
    mark = ImageOps.contain(logo, (max(1,int(size*.9)),)*2, Image.Resampling.LANCZOS)
    bg.alpha_composite(mark, ((size-mark.width)//2,(size-mark.height)//2))
    return bg.convert("RGB") if opaque else bg

def replace_text(path, pairs):
    p = Path(path)
    if p.exists():
        s = p.read_text(encoding="utf-8")
        for a,b in pairs:
            s = s.replace(a,b)
        p.write_text(s, encoding="utf-8")

p = Path("libs/hbb_common/src/config.rs")
s = p.read_text(encoding="utf-8")
def replace(pattern, value):
    global s
    s, n = re.subn(pattern, lambda _: value, s, flags=re.M)
    if n != 1:
        raise SystemExit("Expected source declaration not found: " + pattern)
replace(r'^\s*pub static ref APP_NAME: RwLock<String> = RwLock::new\("RustDesk"\.to_owned\(\)\);', '    pub static ref APP_NAME: RwLock<String> = RwLock::new("Schutz360".to_owned());')
replace(r'^pub const RENDEZVOUS_SERVERS:[^;]+;', 'pub const RENDEZVOUS_SERVERS: &[&str] = &["' + host + '"];')
replace(r'^pub const RS_PUB_KEY:[^;]+;', 'pub const RS_PUB_KEY: &str = "' + key + '";')
entries = ', '.join('("'+k+'".to_owned(), "'+v+'".to_owned())' for k,v in [('custom-rendezvous-server',host),('relay-server',host+':21117'),('key',key)])
replace(r'^\s*pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = Default::default\(\);', '    pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = RwLock::new(HashMap::from(['+entries+']));')
p.write_text(s, encoding="utf-8")

# Shared Flutter resources (pubspec includes assets/).
Path("flutter/assets/AGPL-3.0.txt").write_bytes(Path("LICENCE").read_bytes())
for name in ("logo.png", "logo_light.png", "logo_dark.png"):
    # Preserve the original PNG alpha channel; no rectangular white background.
    # Dark theme uses a light neutral variant of the black artwork, preserving red.
    artwork = logo.copy()
    if name == "logo_dark.png":
        pixels = []
        for r, g, b, a in artwork.getdata():
            if a and max(r, g, b) - min(r, g, b) <= 35:
                light = max(215, 255 - max(r, g, b))
                pixels.append((light, light, light, a))
            else:
                pixels.append((r, g, b, a))
        artwork.putdata(pixels)
    mark = ImageOps.contain(artwork,(580,180),Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA",(mark.width+20,mark.height+20),(0,0,0,0))
    canvas.alpha_composite(mark,(10,10))
    canvas.save(Path("flutter/assets")/name)
square(256).save("flutter/assets/icon.png")
data = io.BytesIO()
square(256).save(data,"PNG")
Path("flutter/assets/icon.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256"><image width="256" height="256" href="data:image/png;base64,'+base64.b64encode(data.getvalue()).decode()+'"/></svg>',encoding="utf-8")
for file in ("res/icon.ico","res/tray-icon.ico","flutter/windows/runner/resources/app_icon.ico"):
    if Path(file).exists():
        square(256).save(file,"ICO",sizes=[(16,16),(24,24),(32,32),(48,48),(64,64),(128,128),(256,256)])
if Path("res/icon.png").exists():
    square(256).save("res/icon.png","PNG")
# Replace existing platform launcher icons in place, retaining filenames and dimensions.
for folder in [Path("flutter/macos"),Path("flutter/ios")]:
    for manifest in folder.rglob("Contents.json"):
        if "appicon" not in str(manifest.parent).lower():
            continue
        for item in json.loads(manifest.read_text()).get("images",[]):
            name = item.get("filename")
            if name and (manifest.parent/name).is_file():
                dest=manifest.parent/name
                with Image.open(dest) as old:
                    size=old.size
                square(max(size), opaque=folder.name=="ios").resize(size,Image.Resampling.LANCZOS).save(dest,"PNG")
    for icon in folder.rglob("*.icns"):
        square(1024).save(icon,"ICNS")
for file in Path("flutter/android/app/src/main/res").glob("mipmap*/ic_launcher*.png"):
    with Image.open(file) as old:
        size=old.size
    square(max(size),opaque=False).resize(size,Image.Resampling.LANCZOS).save(file,"PNG")
# Use the already replaced legacy launcher icons rather than upstream adaptive artwork.
for file in Path("flutter/android/app/src/main/res").glob("mipmap*/ic_launcher*.xml"):
    if file.parent.name.startswith("mipmap-anydpi"):
        file.unlink()
replace_text("flutter/windows/runner/Runner.rc", [('"RustDesk Remote Desktop"','"Schutz360 Remote Support"'),('VALUE "ProductName", "RustDesk"','VALUE "ProductName", "Schutz360 Remote Support"')])
replace_text("flutter/windows/runner/main.cpp", [('L"RustDesk"','L"Schutz360"')])
replace_text("flutter/android/app/src/main/AndroidManifest.xml", [('android:label="RustDesk"','android:label="Schutz360"'),('android:label="RustDesk Input"','android:label="Schutz360 Input"')])
replace_text("flutter/linux/my_application.cc", [('gtk_window_set_title(window, "rustdesk")','gtk_window_set_title(window, "Schutz360")')])
replace_text("res/rustdesk.desktop", [('Name=RustDesk','Name=Schutz360')])
replace_text("flutter/ios/Runner/Info.plist", [('<string>RustDesk</string>','<string>Schutz360</string>')])
# Keep internal macOS product name and executable paths stable; add visible display name.
p=Path("flutter/macos/Runner/Info.plist")
if p.exists():
    s=p.read_text(encoding="utf-8")
    if "<key>CFBundleDisplayName</key>" not in s:
        s=s.replace("<key>CFBundleName</key>","<key>CFBundleDisplayName</key>\n\t<string>Schutz360</string>\n\t<key>CFBundleName</key>",1)
    p.write_text(s,encoding="utf-8")
# Preserve internal bundle identifier and executable/service names for compatibility.
# Visible display names are independent of those internal paths.
marker = Path(".github/schutz360-release-version")
if marker.is_file():
    version = marker.read_text().strip()
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Invalid Schutz360 release marker")
    common = Path("flutter/lib/common.dart")
    code = common.read_text(encoding="utf-8")
    code, count = re.subn(r"const schutz360ReleaseVersion = '[^']+';", "const schutz360ReleaseVersion = '" + version + "';", code)
    if count != 1:
        raise SystemExit("Missing Schutz360 release version declaration")
    common.write_text(code, encoding="utf-8")
print("Schutz360 defaults and transparent branding applied")
