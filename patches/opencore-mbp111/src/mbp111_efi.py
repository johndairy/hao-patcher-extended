"""Inject CryptexFixup.kext and -crypt_force_avx on Haswell MacBookPro11,1 so apfs grafts modified OS cryptexes."""
from pathlib import Path
import plistlib
import sys
import zipfile

NV_APPLE_GUID = "7C436110-AB2A-4BBB-A880-FE41995C9F82"
WANT_ARGS = ("-crypt_force_avx", "-no_compat_check")


def install_cryptexfixup(esp: Path, oclp_root: Path | None) -> None:
    dst = esp / "EFI/OC/Kexts/CryptexFixup.kext"
    if not (dst / "Contents/MacOS/CryptexFixup").is_file():
        if not oclp_root:
            raise RuntimeError("CryptexFixup.kext missing from ESP and OCLP path not given")
        zpath = oclp_root / "payloads/Kexts/Acidanthera/CryptexFixup-v1.0.5-RELEASE.zip"
        with zipfile.ZipFile(zpath) as zf:
            for rel in ("Contents/Info.plist", "Contents/MacOS/CryptexFixup"):
                out = dst / rel
                out.parent.mkdir(parents=True, exist_ok=True)
                out.write_bytes(zf.read(f"CryptexFixup.kext/{rel}"))
        (dst / "Contents/MacOS/CryptexFixup").chmod(0o755)


def apply(esp: Path, oclp_root: Path | None = None) -> None:
    install_cryptexfixup(esp, oclp_root)
    cfg_p = esp / "EFI/OC/config.plist"
    cfg = plistlib.loads(cfg_p.read_bytes())
    add = cfg.setdefault("Kernel", {}).setdefault("Add", [])
    entry = {
        "Arch": "x86_64",
        "BundlePath": "CryptexFixup.kext",
        "Comment": "Allow modified OS cryptex root hash on AVX2 Haswell",
        "Enabled": True,
        "ExecutablePath": "Contents/MacOS/CryptexFixup",
        "MaxKernel": "",
        "MinKernel": "22.0.0",
        "PlistPath": "Contents/Info.plist",
    }
    for i, item in enumerate(add):
        if item.get("BundlePath") == "CryptexFixup.kext":
            add[i] = entry
            break
    else:
        idx = next((i + 1 for i, x in enumerate(add) if x.get("BundlePath") == "Lilu.kext"), len(add))
        add.insert(idx, entry)

    nv_add = cfg.setdefault("NVRAM", {}).setdefault("Add", {}).setdefault(NV_APPLE_GUID, {})
    args = nv_add.get("boot-args", "").split()
    for a in WANT_ARGS:
        if a not in args:
            args.append(a)
    nv_add["boot-args"] = " ".join(args)
    nv_del = cfg.setdefault("NVRAM", {}).setdefault("Delete", {}).setdefault(NV_APPLE_GUID, [])
    if "boot-args" not in nv_del:
        nv_del.append("boot-args")
    cfg_p.write_bytes(plistlib.dumps(cfg))


if __name__ == "__main__":
    esp_a = Path(sys.argv[1])
    oclp_a = Path(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2] else None
    apply(esp_a, oclp_a)
