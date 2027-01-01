# hao-patcher-extended

Run **macOS 27.2.1 (Golden Gate, `26B131`)** on unsupported Intel MacBook Pros.

Extended from [lythka/hao-patcher](https://github.com/lythka/hao-patcher) (built for the Mid 2012 13-inch `MacBookPro9,2`), this fork adds support for the **2019 16-inch MacBook Pro (`MacBookPro16,1`)**, **Beta** support for the **13-inch Retina MacBook Pro (`MacBookPro11,1`, Late 2013 / Mid 2014)**, and **Experimental** non-Metal support for the **2011 13-inch and 15-inch MacBook Pros (`MacBookPro8,1` and `MacBookPro8,2`)**.

<img width="3584" height="2240" alt="file" src="https://github.com/user-attachments/assets/115dcca5-4b3e-461f-b3cb-8c685bf2e62e" />

macOS 27 drops official Intel support. Images are built locally on your Mac by combining Golden Gate's System and Data volumes, Intel drivers from macOS 26 (Tahoe), OpenCore Legacy Patcher boot support, and [hao-runtime](https://github.com/lythka/hao-runtime) for running ARM-only programs on Intel CPUs. No Apple binaries are hosted in this repository or its releases.

![macOS 27.2.1 on an Intel MacBook Pro: About This Mac, Control Center and widgets](docs/images/desktop-intel.jpg)

[Patch Catalog](docs/PATCHES.md) · [Manifest](docs/MANIFEST.md) · [Install Guide](docs/install.md) · [Building](docs/building.md) · [Security](docs/security.md) · [Upstream](https://github.com/lythka/hao-patcher)

## Supported Models

| Model | Status | Working Drivers | Not Working / Limitations |
|---|---|---|---|
| **MacBook Pro (16-inch, 2019)** (`MacBookPro16,1`) | **Supported** | Graphics (AMD & Intel Metal with automatic GPU switching), Wi-Fi, Bluetooth, speakers & mic, camera, Touch Bar, keyboard & trackpad, USB-C displays (auto/AMD GPU), About This Mac model/year, sleep/wake | External USB-C displays require automatic or AMD GPU mode (disabled in Intel-only mode) |
| **MacBook Pro (13-inch, Mid 2012)** (`MacBookPro9,2`) | **Supported** | Graphics (Intel HD 4000 Metal), Wi-Fi, Ethernet, Bluetooth, speakers & mic, camera, keyboard & trackpad, USB 3, SD card slot, About This Mac model/year, sleep/wake | None on core hardware (upstream baseline) |
| **MacBook Pro (Retina, 13-inch, Late 2013 / Mid 2014)** (`MacBookPro11,1`) | **Beta** | Graphics (Intel Iris 5100 Metal), Wi-Fi, Bluetooth, speakers & mic, FaceTime HD camera, keyboard & trackpad, Apple PCIe SSD, USB 3, SD card slot, About This Mac model/year, sleep/wake | External HDMI / Thunderbolt 2 displays and Continuity features pending full pass |
| **MacBook Pro (15-inch, Early / Late 2011)** (`MacBookPro8,2`) | **Experimental** | Graphics (AMD & Intel OpenGL), Wi-Fi, Ethernet, Bluetooth, speakers & mic, keyboard & trackpad, About This Mac model/year, sleep/wake | Metal-only apps, dynamic GPU muxing, brightness keys on Intel GPU, Control Center sliders |
| **MacBook Pro (13-inch, Early / Late 2011)** (`MacBookPro8,1`) | **Experimental** | Graphics (Intel HD 3000 OpenGL, Single-Link LVDS), Wi-Fi, Ethernet, Bluetooth, speakers & mic, keyboard & trackpad, SD card slot, About This Mac model/year | Pass `--unproven` when creating the USB installer; Metal-only apps, Control Center sliders |
| **Generic Intel (`x86_64`)** | **Experimental** | Basic software display for QEMU and test VMs | Pass `--unproven`; no Mac hardware drivers or GPU acceleration |

## Quick Start: Create a Bootable USB Installer

You will need:
- Any Intel or Apple Silicon Mac running **macOS 13 (Ventura) or newer** (including an Intel Mac already running macOS 27 with `hao`)
- A **64 GB or larger USB drive** (everything on this USB drive will be erased)
- About **60 GB of free disk space** on the Mac creating the USB drive

### 1. Set Up Command Line Tools & Find Your USB Drive

Open **Terminal** on the Mac where you are creating the USB stick and run:

```sh
# Install Apple Command Line Tools if not already present (needed for codesign)
xcode-select -p >/dev/null 2>&1 || xcode-select --install

# Plug in your 64 GB+ USB drive and note its whole-disk name (e.g. disk2 or disk4)
diskutil list external physical
```

*(If the Command Line Tools installer window opens, let it finish before continuing.)*

### 2. Download `hao` and Build the USB Stick

Create a working folder (so downloads can resume if interrupted), fetch the standalone `hao` bootstrap script, and run it:

```sh
mkdir -p ~/hao-usb && cd ~/hao-usb
curl -fsSL https://github.com/johndairy/hao-patcher-extended/releases/latest/download/hao -o hao
chmod +x hao
./hao
```

`hao` verifies the release's Ed25519 signatures (`release.json.sig` and `SHA256SUMS.sig`), downloads its own pinned Python runtime, and asks up to three numbered questions:
1. **Target Mac:** Choose your MacBook Pro model (`MacBookPro16,1`, `MacBookPro11,1`, `MacBookPro9,2`, or `MacBookPro8,2`; pass `./hao --unproven` to include experimental `MacBookPro8,1`).
2. **USB Drive:** Choose your external `64 GB+` USB drive (`diskN`) and confirm erasing it (asks for your macOS administrator password once).
3. **GPU Mode (dual-GPU Macs):** Choose **`auto`** (Automatic Graphics Switching on `MacBookPro16,1`), **`dgpu`** (AMD Radeon GPU; required for external USB-C monitors on `MacBookPro16,1`), or **`igpu`** (Intel integrated graphics; internal display only).

`hao` then downloads the pinned Apple installers and open-source release archive, checks every file by SHA-256, builds donor components locally, writes the bootable USB stick, and ejects it when finished. If a download is interrupted, run `./hao` again in `~/hao-usb` to resume.

### 3. Allow External Boot on T2 Macs (`MacBookPro16,1` Only)

Before booting the USB installer on a **2019 16-inch MacBook Pro (`MacBookPro16,1`)**, allow external media in T2 Startup Security Utility once:
1. Shut down, then power on while holding **Command (⌘) + R** to enter built-in macOS Recovery.
2. In the top menu bar, open **Utilities → Startup Security Utility** and authenticate.
3. Set **Secure Boot** to **No Security** and **Allowed Boot Media** to **Allow booting from external or removable media**.

*(Non-T2 Macs such as `MacBookPro11,1`, `MacBookPro9,2`, `MacBookPro8,2`, and `MacBookPro8,1` can skip this step.)*

### 4. Boot the USB Installer & Install macOS 27.2.1

1. Plug the USB installer into the target MacBook Pro and hold **Option (⌥)** immediately while powering on.
2. Select **EFI Boot** (OpenCore), then pick the **Recovery** entry.
3. Once Recovery opens, click **Utilities → Terminal** in the top menu bar and run:

```sh
/Volumes/HAO/install
```

4. Confirm your internal drive when prompted. Note that **this erases the entire internal drive** and installs macOS 27.2.1; see [docs/install.md](docs/install.md) for details.

After first boot into macOS 27.2.1, you can verify every patched file against its manifest or check AOT binary-translation status in Terminal:

```sh
hao verify
hao aot --status
```

## Developer Setup (From a Git Clone)

To run `hao` directly from a source checkout, inspect recipes, or test changes locally, install **Xcode Command Line Tools** and **Python 3.14** (from [python.org](https://www.python.org/downloads/macos/) or Homebrew):

```sh
# 1. Install Xcode Command Line Tools and Python 3.14
xcode-select -p >/dev/null 2>&1 || xcode-select --install
brew install python@3.14

# 2. Clone the repository
git clone https://github.com/johndairy/hao-patcher-extended.git ~/hao-patcher-extended
cd ~/hao-patcher-extended

# 3. Pull the latest signed release manifest beside tools/hao/hao
REL="https://github.com/johndairy/hao-patcher-extended/releases/latest/download"
for f in release.json release.json.sig SHA256SUMS SHA256SUMS.sig; do
  curl -fsSL "$REL/$f" -o "tools/hao/$f"
done

# 4. Verify release signatures, check host readiness, and build a USB installer
export SSL_CERT_FILE=/etc/ssl/cert.pem
PY="$(command -v python3.14 || command -v python3)"
"$PY" -I tools/hao/hao verify-release tools/hao
"$PY" -I tools/hao/hao doctor
"$PY" -I tools/hao/hao create-installer
```

*(Note: Pre-built Metal 3802 `.metallib` repairs use the pinned `metal-llvm` 15.0.7 toolchain, so `MacBookPro16,1`, `MacBookPro11,1`, `MacBookPro9,2`, `MacBookPro8,2`, and `MacBookPro8,1` require only Command Line Tools.)*

### Direct External SSD Build (Advanced)

On a developer host with a populated `store/` (and SIP filesystem protection disabled / AMFI relaxed), you can stage a kit and assemble macOS 27.2.1 directly onto an external USB-C or Thunderbolt SSD (`/dev/diskN`) without a separate installer stick:

```sh
PY="$(command -v python3.14 || command -v python3)"
"$PY" -I pipeline/golden-run pipeline/assemblies/mbp161-26B131.json \
  --stage-kit --work ~/hao-usb-work/stage --record ~/hao-usb-work/record

sudo "$PY" -I tools/hao/hao build-disk /dev/diskN \
  --model MacBookPro16,1 \
  --kit ~/hao-usb-work/stage/share \
  --work ~/hao-usb-work/assemble
```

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
| `packs/` | Hardware and OS recipe packs (`base`, `mbp161`, `mbp111`, `mbp92`, `mbp82`, `mbp81`, `intel-haswell`, `metal-3802`, `nonmetal-common`) |
| `tools/` | `hao` CLI, `acquire`, `cache-dylib`, `edit-engine`, and contract checks |
| `docs/` | [Manifest](docs/MANIFEST.md), [patch catalog](docs/PATCHES.md), architecture, and build guides |

## Credits

Extended from [lythka/hao-patcher](https://github.com/lythka/hao-patcher) and [lythka/hao-runtime](https://github.com/lythka/hao-runtime). Built on [OpenCore Legacy Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher), [OpenCore](https://github.com/acidanthera/OpenCorePkg), [Lilu](https://github.com/acidanthera/Lilu), [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK), [MetallibSupportPkg](https://github.com/dortania/MetallibSupportPkg), [Apple's XNU sources](https://github.com/apple-oss-distributions/xnu), [LLVM](https://llvm.org/), and [QEMU](https://www.qemu.org/).

This product includes software developed by Dortania and the OpenCore Legacy
Patcher contributors.

## License

Original code is available under the [MIT license](LICENSE). Third-party code and
Apple components keep their own terms; see [NOTICE.md](NOTICE.md).
