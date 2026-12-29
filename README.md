# hao-patcher-extended

Run **macOS 27.2.1 (Golden Gate, `26B131`)** on Intel MacBook Pros.

This fork extends [lythka/hao-patcher](https://github.com/lythka/hao-patcher) beyond the Mid 2012 13-inch `MacBookPro9,2`, adding full support for the **2019 16-inch MacBook Pro (`MacBookPro16,1`)** and experimental non-Metal support for the **Early 2011 15-inch MacBook Pro (`MacBookPro8,2`)**. Next up is the **13-inch Retina MacBook Pro (`MacBookPro11,1`, Late 2013 / Mid 2014)**.

macOS 27 does not support Intel Macs natively. Each image combines Golden Gate's System and Data volumes with Intel kernel extensions and `x86_64` donor files from macOS 26 (Tahoe), OpenCore / OpenCore Legacy Patcher boot patches, model-specific runtime fixes, and [hao-runtime](https://github.com/lythka/hao-runtime) to run ARM-only binaries on Intel CPUs.

![macOS 27.2.1 on an Intel MacBook Pro: About This Mac, Control Center and widgets](docs/images/desktop-intel.jpg)

[Patch Catalog](docs/PATCHES.md) · [Manifest](docs/MANIFEST.md) · [Building](docs/building.md) · [Security Model](docs/security.md) · [Upstream Project](https://github.com/lythka/hao-patcher)

## Supported Hardware

| Mac Model | Assembly / Profile | Status | Graphics, Audio & Hardware Summary |
|---|---|---|---|
| **MacBook Pro (16-inch, 2019)** (`MacBookPro16,1` · `Mac-E1008331FDC96864`) | `mbp161-26B131` | **Proven** | Coffee Lake Core i7/i9 + Apple T2. Full Metal & Liquid Glass in exclusive dGPU (**AMD Radeon Pro 5300M/5500M/5600M**, external USB-C displays supported) or exclusive iGPU (**Intel UHD 630**) mode via `libm161_amd_mtl.dylib`; all **6 internal T2 speakers** with woofer/tweeter crossover & cabinet EQ (`BridgeAudioSP` + `DeviceDSPDatabase.plist`); Force Touch trackpad, Touch Bar, `BCM4364` Wi-Fi + menu bar status, Bluetooth, camera/mic, sleep/wake |
| **MacBook Pro (13-inch, Mid 2012)** (`MacBookPro9,2` · `Mac-6F01561E16C75D06`) | `mbp92-26B131` | **Proven** (upstream baseline) | Ivy Bridge + **Intel HD Graphics 4000**. Accelerated Metal via repaired shader libraries, `metal-argbuf` argument-buffer & ASTC support, Maps 3D, Weather maps, SceneKit, Wi-Fi, Ethernet, Bluetooth, audio, sleep/wake |
| **MacBook Pro (15-inch, Early 2011)** (`MacBookPro8,2` · `Mac-94245A3940C91C80`) | `mbp82-26B131` | **Experimental** (boot-verified) | Sandy Bridge Core i7 + **Intel HD 3000 / AMD Radeon HD 6490M–6770M**. Non-Metal OpenGL desktop via `QuartzCor2`/`SkyLght2` re-export shims, CVM 32023 (`libGLVMPlugin32023.dylib`), and `NonMetalAccelFix.kext` v1.0.14 with exclusive `--gpu {dgpu,igpu}` selection (see known issues below) |
| **MacBook Pro (Retina, 13-inch, Late 2013 / Mid 2014)** (`MacBookPro11,1`) | *In progress* | **Planned (Next)** | Haswell Core i5/i7 + **Intel Iris 5100** (legacy Metal 3802 + Broadcom `BCM4360` Wi-Fi bring-up next) |
| **Generic x86_64 Baseline** | `generic-26B131` | **Experimental** | Software-graphics baseline for QEMU virtual machines and x86_64 test hosts (requires an Intel CPU with `SSE4.2` and `POPCNT`) |

### Model Notes & Known Limitations

- **`MacBookPro16,1` GPU Mode Selection:** Dynamic runtime GMUX switching is disabled to avoid Darwin 27 compositor mux stalls. At build or install time, select either **Dedicated GPU (`dgpu`)** for Radeon Pro Metal acceleration and external displays on AC/battery, or **Integrated GPU (`igpu`)** for cooler battery operation on the internal Retina display (with the PCIe dGPU powered off via OpenCore).
- **`MacBookPro8,2` Non-Metal Known Issues:**
  - Interactive display brightness control is unavailable in `--gpu igpu` mode (the panel stays at the boot GMUX level; lid-close backlight sleep/wake works).
  - Adjusting volume or brightness sliders in Control Center crashes Control Center or the menu bar in both GPU modes.
  - Some pop-up click targets have a hit-testing offset, and Metal-only apps without an OpenGL or CoreGraphics fallback cannot render.

## No Apple Binary Redistribution

This repository and its GitHub Releases do not host or redistribute Apple binaries, frameworks, kernel extensions, or property lists.

Every input in [`pipeline/release-classes.json`](pipeline/release-classes.json) is separated by provenance:
- **`ours` (Published in GitHub Releases):** Open-source tools, kexts, and Mach-O interposer shims compiled from this repository and [`hao-runtime`](https://github.com/lythka/hao-runtime) (MIT / BSD / Apache-2.0 / APSL 2.0).
- **`download` (Fetched directly from upstream servers):** Apple's `26B131` macOS 27.2.1 Restore IPSW, Apple's `25G342` macOS 26 Tahoe `InstallAssistant.pkg`, Apple's `25G342` Kernel Debug Kit, CPython, OpenCore, and OCLP `PatcherSupportPkg`, fetched directly onto your Mac by `tools/acquire` and verified by SHA-256.
- **`made-on-mac` (Built locally on your Mac, never uploaded):** Donor bundles, normalized `dyld_shared_cache` libraries, repaired shaders, and rebuilt cryptex caches produced locally on your build Mac via `pipeline/make-on-mac`.

## Install

### Option A: Create a Bootable USB Installer (`64 GB+` USB Drive)

On an Intel or Apple Silicon Mac running **macOS 13 Ventura or newer** (not a Mac already running `hao`), with a **64 GB+ USB drive** and at least **60 GB of free disk space**:

```sh
curl -fsSL https://github.com/johndairy/hao-patcher-extended/releases/latest/download/hao -o hao && sh hao
```

1. Choose your target Mac (`MacBookPro16,1`, `MacBookPro9,2`, or `MacBookPro8,2`), exclusive GPU mode (on dual-GPU models), and target USB drive.
2. `hao` downloads the pinned Apple installers and open-source release bundle (checking every file by size and SHA-256), builds the donor inputs locally, and writes OpenCore + Recovery and the installation kit to the USB drive.
3. Boot the target MacBook Pro while holding **Option**, choose **EFI Boot**, open **Utilities -> Terminal** in Recovery, and run `/Volumes/HAO/install` (erases and installs onto the target Mac's internal SSD). See [`docs/install.md`](docs/install.md) for full details.

### Option B: Build Directly Onto an External USB / Thunderbolt SSD From a Clone

To test macOS 27.2.1 on an external SSD without touching your Mac's internal drive:

```sh
git clone https://github.com/johndairy/hao-patcher-extended.git
cd hao-patcher-extended
```

Once `store/` is populated (via `tools/acquire/acquire`, `pipeline/place`, and `pipeline/make-on-mac` against a release manifest, or from an existing `--assets` store), stage a kit and assemble directly onto an external physical disk (`/dev/diskN`):

```sh
python3 -I pipeline/golden-run pipeline/assemblies/mbp161-26B131.json \
  --stage-kit --work ~/hao-usb-work/stage --record ~/hao-usb-work/record

sudo python3 -I tools/hao/hao build-disk /dev/diskN \
  --model MacBookPro16,1 \
  --kit ~/hao-usb-work/stage/share \
  --work ~/hao-usb-work/assemble
```

Once booted into Golden Gate, check installed file hashes and patch state in Terminal:

```sh
hao status && hao verify
```

## Risks

**Reduced security.** hao is a developer preview with reduced security: it is not as secure as macOS on a supported Mac. System Integrity Protection is partly off, Apple Mobile File Integrity (code-signature enforcement) is relaxed, and the sealed system volume and Secure Boot are off. Install it only on a Mac that holds nothing you need to protect.

Use hao-patcher only on a **dedicated test Mac** whose contents you can lose.

- Installing an image overwrites the whole target disk. Back up all personal files and keys before proceeding.
- [docs/security.md](docs/security.md) lists each security change; report a vulnerability privately ([SECURITY.md](SECURITY.md)).
- hao-runtime changes System files in place without ARM Pointer Authentication (PAC) enforcement and has no uninstaller; see its [Read first](https://github.com/lythka/hao-runtime#read-first). Its binary translation is experimental and can crash programs or damage their data.
- To recover: hold **Option** at startup and boot another disk or Internet Recovery (**Command-Option-R**), reset NVRAM (**Command-Option-P-R**), then erase the disk and reinstall a supported macOS or restore a backup.

## Building & Tests

See [`docs/building.md`](docs/building.md) for inputs and QEMU workflows, [`docs/architecture.md`](docs/architecture.md) for system design, and [`CONTRIBUTING.md`](CONTRIBUTING.md) for recipe conventions.

| Path | Contents |
|---|---|
| `pipeline/` | Image assembly stages (`golden-run`, `golden-assemble.sh`), targets, assemblies, input pins, and `release-cut` |
| `patches/` | Installation recipes (`golden-gate-mbp161-*`, `opencore-mbp161`, `golden-gate-nonmetal-*`, etc. — see [`docs/PATCHES.md`](docs/PATCHES.md)) |
| `packs/` | Model and base recipe packs (`base.json`, `mbp161.json`, `mbp82.json`, `mbp92.json`) |
| `tools/` | `hao` CLI (`tools/hao`), `acquire`, `cache-dylib`, `edit-engine`, `oclp-hardware`, and `hao-contract` |
| `cache/` | Legacy Metal library and shader repair tooling |
| `docs/` | Generated [`MANIFEST.md`](docs/MANIFEST.md), [`PATCHES.md`](docs/PATCHES.md), architecture, and build guides |

Run the validation suites after modifying recipes or pins:

```sh
python3 -I -B -m unittest discover -s patches/golden-gate-mbp161-runtime-fixes/tests -v
python3 -I -B -m unittest discover -s pipeline/tests -p test_patches.py -v
python3 -I -B -m unittest discover -s pipeline/tests -p test_manifest.py -k test_manifest_is_current -v
```

## Credits

Extended from [lythka/hao-patcher](https://github.com/lythka/hao-patcher) and [lythka/hao-runtime](https://github.com/lythka/hao-runtime). Built on [OpenCore Legacy Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher), [OpenCore](https://github.com/acidanthera/OpenCorePkg), [Lilu](https://github.com/acidanthera/Lilu), [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK), [MetallibSupportPkg](https://github.com/dortania/MetallibSupportPkg), [Apple's XNU sources](https://github.com/apple-oss-distributions/xnu), [LLVM](https://llvm.org/), and [QEMU](https://www.qemu.org/).

This product includes software developed by Dortania and the OpenCore Legacy
Patcher contributors.

## License

Original code is available under the [MIT license](LICENSE). Third-party code and
Apple components keep their own terms; see [NOTICE.md](NOTICE.md).
