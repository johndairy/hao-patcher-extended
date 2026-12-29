# hao-patcher-extended

Run **macOS 27.2.1 (Golden Gate, `26B131`)** on unsupported Intel MacBook Pros.

Extended from [lythka/hao-patcher](https://github.com/lythka/hao-patcher) (built for the Mid 2012 13-inch `MacBookPro9,2`), this fork adds support for the **2019 16-inch MacBook Pro (`MacBookPro16,1`)** and experimental non-Metal support for the **Early 2011 15-inch MacBook Pro (`MacBookPro8,2`)**. Next on the roadmap is the **13-inch Retina MacBook Pro (`MacBookPro11,1`, Late 2013 / Mid 2014)**.

macOS 27 drops official Intel support. Images are assembled locally from Golden Gate's System and Data volumes, Intel drivers and `x86_64` donor files from macOS 26 (Tahoe), OpenCore Legacy Patcher boot support, and [hao-runtime](https://github.com/lythka/hao-runtime) for running ARM-only programs on Intel CPUs.

![macOS 27.2.1 on an Intel MacBook Pro: About This Mac, Control Center and widgets](docs/images/desktop-intel.jpg)

[Patch Catalog](docs/PATCHES.md) · [Manifest](docs/MANIFEST.md) · [Building](docs/building.md) · [Security](docs/security.md) · [Upstream](https://github.com/lythka/hao-patcher)

## Supported Models

| Model | Profile | Status | Working Hardware | Notes & Known Limits |
|---|---|---|---|---|
| **MacBook Pro (16-inch, 2019)** (`MacBookPro16,1`) | `mbp161-26B131` | **Supported** | Metal & Liquid Glass (Radeon Pro 5300M/5500M/5600M or UHD 630), 6-speaker audio, Wi-Fi, Bluetooth, Touch Bar, Force Touch trackpad, camera/mic, USB-C displays (`dgpu`), sleep/wake | Dynamic GPU switching is disabled; choose `dgpu` or `igpu` at install (`igpu` disables external displays) |
| **MacBook Pro (13-inch, Mid 2012)** (`MacBookPro9,2`) | `mbp92-26B131` | **Supported** | Metal & Liquid Glass (Intel HD 4000), Maps 3D & Weather maps, Wi-Fi, Ethernet, Bluetooth, audio, camera/mic, USB 3, SD slot, sleep/wake | Upstream baseline target |
| **MacBook Pro (15-inch, Early 2011)** (`MacBookPro8,2`) | `mbp82-26B131` | **Experimental** | Non-Metal OpenGL desktop (HD 3000 or Radeon HD 6490M–6770M), Wi-Fi, Ethernet, Bluetooth, audio, keyboard/trackpad, sleep/wake | Choose `dgpu` or `igpu` at install; Metal-only apps unsupported; Control Center sliders crash menu bar; fixed brightness on `igpu`; minor pop-up click offsets |
| **MacBook Pro (Retina, 13-inch, Late 2013 / Mid 2014)** (`MacBookPro11,1`) | — | **Planned** | Next target in development (Haswell + Intel Iris 5100) | Not yet available |
| **Generic Intel (`x86_64`)** | `generic-26B131` | **Experimental** | Software graphics baseline for QEMU and test VMs | Requires `SSE4.2` + `POPCNT`; not for Mac hardware |

## Install

### USB Installer (`64 GB+` USB Drive)

On an Intel or Apple Silicon Mac running **macOS 13 or newer** (not one already running `hao`), with a **64 GB+ USB drive** and about **60 GB of free disk space**:

```sh
curl -fsSL https://github.com/johndairy/hao-patcher-extended/releases/latest/download/hao -o hao && sh hao
```

1. Select your target Mac, GPU mode (on dual-GPU models), and USB drive.
2. `hao` downloads the pinned Apple installers and open-source release archive, checks every file by SHA-256, builds donor inputs locally, and writes the bootable USB drive. (No Apple binaries are hosted in this repository or its releases.)
3. Hold **Option** at startup on the target Mac, boot **EFI Boot**, open **Utilities -> Terminal** in Recovery, and run `/Volumes/HAO/install` (erases the target Mac's internal drive). See [docs/install.md](docs/install.md) for details.

### External SSD Build (From a Clone)

To assemble macOS 27.2.1 directly onto an external USB or Thunderbolt SSD (`/dev/diskN`) from a prepared checkout without modifying your internal drive:

```sh
python3 -I pipeline/golden-run pipeline/assemblies/mbp161-26B131.json \
  --stage-kit --work ~/hao-usb-work/stage --record ~/hao-usb-work/record

sudo python3 -I tools/hao/hao build-disk /dev/diskN \
  --model MacBookPro16,1 \
  --kit ~/hao-usb-work/stage/share \
  --work ~/hao-usb-work/assemble
```

On an installed system, check patch status and file hashes with `hao status && hao verify`.

## Risks

**Reduced security.** hao is a developer preview with reduced security: it is not as secure as macOS on a supported Mac. System Integrity Protection is partly off, Apple Mobile File Integrity (code-signature enforcement) is relaxed, and the sealed system volume and Secure Boot are off. Install it only on a Mac that holds nothing you need to protect.

Use hao-patcher only on a **dedicated test Mac** whose contents you can lose.

- Installing an image overwrites the whole target disk.
- [docs/security.md](docs/security.md) lists each security change; report a vulnerability privately ([SECURITY.md](SECURITY.md)).
- hao-runtime changes System files in place and has no uninstaller; see its [Read first](https://github.com/lythka/hao-runtime#read-first). Its binary translation is experimental and can crash programs or damage their data.
- To recover: hold **Option** at startup and boot another disk or Internet Recovery (**Command-Option-R**), reset NVRAM (**Command-Option-P-R**), then erase the disk and reinstall a supported macOS or restore a backup.

## Building

See [docs/building.md](docs/building.md) for build inputs and QEMU testing, [docs/architecture.md](docs/architecture.md) for how layers fit together, and [CONTRIBUTING.md](CONTRIBUTING.md) for recipe conventions and tests.

| Path | Contents |
|---|---|
| `pipeline/` | Image assembly, input pins, targets, profiles, and `release-cut` |
| `patches/` | Installation recipes, one folder per fix ([catalog](docs/PATCHES.md)) |
| `packs/` | Hardware and OS recipe packs (`base`, `mbp161`, `mbp82`, `mbp92`) |
| `tools/` | `hao` CLI, `acquire`, `cache-dylib`, `edit-engine`, and contract checks |
| `docs/` | [Manifest](docs/MANIFEST.md), [patch catalog](docs/PATCHES.md), architecture, and build guides |

## Credits

Extended from [lythka/hao-patcher](https://github.com/lythka/hao-patcher) and [lythka/hao-runtime](https://github.com/lythka/hao-runtime). Built on [OpenCore Legacy Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher), [OpenCore](https://github.com/acidanthera/OpenCorePkg), [Lilu](https://github.com/acidanthera/Lilu), [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK), [MetallibSupportPkg](https://github.com/dortania/MetallibSupportPkg), [Apple's XNU sources](https://github.com/apple-oss-distributions/xnu), [LLVM](https://llvm.org/), and [QEMU](https://www.qemu.org/).

This product includes software developed by Dortania and the OpenCore Legacy
Patcher contributors.

## License

Original code is available under the [MIT license](LICENSE). Third-party code and
Apple components keep their own terms; see [NOTICE.md](NOTICE.md).
