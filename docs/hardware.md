# TB371FC hardware

These facts hold for every kernel and OS. They come from a stock TB371FC's Android (live DT, sysfs, dumpsys), the stock device tree, and on-device Linux runs.
The detailed per-subsystem records live in the [TB371FC-6.12 hardware matrix](https://github.com/cyjin-yl/TB371FC-6.12/blob/main/docs/HARDWARE_MATRIX.md) and its `docs/research/` notes.

| Block | Part / wiring | Linux driver (6.12 line) | Notes |
|---|---|---|---|
| SoC | Qualcomm SM8250 (Snapdragon 870, "kona"), 8 GB RAM | `sm8250.dtsi` | ABL boots `recovery_a`/`boot_a` images with an appended DTB |
| GPU | Adreno 650 | msm DRM / freedreno, Mesa turnip | Uses the stock zap shader from the firmware partition |
| Display | Dual DSI, 2944x1840, NT36532 (BOE or Tianma), DSC 1.1; 30/60/120/144 Hz | `panel-novatek-nt36523` + TB371FC variant, DPU bonded DSC | First modeset leaves the panel black (see [pitfalls](pitfalls.md#display)) |
| Backlight | Two KTZ8866 sharing one HWEN GPIO | TB371FC dual-KTZ8866 driver | |
| Touch + pen | NT36532 touch over SPI (GPIO40–43, reset 56, IRQ 68), AP500U active pen | NT36523 SPI driver (out of tree) | Pen reporting depends on the panel refresh rate (see [pitfalls](pitfalls.md#touch-and-pen)) |
| Keyboard cover | I2C-HID at SE13 `0x60`, `17ef:6175`; reset 114, wake 108, IRQ 110 | `i2c-hid-of` + wake GPIO patch | Report 6 says whether the cover is attached; mainline patch 0060 makes it a tablet-mode switch |
| Fingerprint | Goodix; interrupt GPIO 23, reset GPIO 85, supply PM8150A L11, no data bus in the stock DT | `tb371fc-fp` (patches 0062 to 0064, 0067, 0076, 0077) | Only the signed secure-world program `goodixfp` talks to the sensor. Enrolling and recognising work with a test tool, the sealed files are kept through a service in Linux; our libfprint driver recognises the enrolled finger and refuses another one ([fingerprint.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/fingerprint.md)) |
| Vibration motor | LRA at the haptics module of the PM8150B (SPMI 3, `0xc000`), 1.697 V, 170 Hz, boost supply switched by PM8150B GPIO 5 | `qcom-pm8150b-haptics` (ours, after the Linux Foundation's `qti-haptics`; patches 0073 to 0075) | Standard force feedback ([haptics.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/haptics.md)) |
| Pen charger | NXP CTN730 wireless charger at I2C `0x28` | `ctn730-wlc` (ours) | |
| Speakers | 4× NXP TFA9894 at `0x34`–`0x37`, TDM | downstream-derived `tfa98xx` | Low volume and short duration only when testing |
| Charger / gauge | PM8150B charger, Mitsumi MM8013 gauge at `0x55` | `qcom_pm8150b_charger` (ours, after the Linux Foundation's `smb5`), `mm8013` | |
| USB-C | DWC3, PM8150B Type-C, PS5169 redriver, FSA4480 audio switch | `ps5169` (by Esteban Urrutia, not yet in mainline; board changes ours), `fsa4480` | |
| Wi-Fi / BT | QCA6390 (PCIe0, UART6) | `ath11k_pci`, `btqca` | |
| Storage | UFS, microSD (SDC2 with a redriver) | `ufs-qcom`, `sdhci-msm` + 1.8 V pad and redriver patches | |
| Cameras | Rear S5K4H7 (CCI0/CSIPHY0) with GT9772 VCM, front HI1339 (CCI1/CSIPHY1) | CAMSS + our sensor drivers | |
| Video | Venus (sm8250) | `venus`; `iris` on 7.x | |
| NPU | NPU230 (Qualcomm "HTA") at `0x9800000` (shared memory `0x9900000`, clock controller `0x9980000`), firmware PAS 23 | `npucc-sm8250` and `qcom_npu`, out of tree | [npu.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/npu.md) in tb371fc-mainline |
| Sensors | IMU `icm4x6xx`, magnetometer, light, hall, all behind the sensor DSP (SLPI) | `hexagonrpcd` and `iio-sensor-proxy` | Values arrive; automatic brightness, rotation and the lid switch work; waking untested. Needs fastrpc patches 0051 and 0052: [sensors.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/sensors.md) |
| FM | `rtc6226` tuner (I2C) | not yet | |

## Stock Android facts used everywhere

- The partitions are A/B, and the active slot is `_a`.
- `recovery_a` is 100 MiB and ends with a 64-byte AVB footer (`AVBf`) in its last 4 KiB block.
- Firmware is in the `modem` partition (`/vendor/firmware_mnt/image/`), plus vendor `/vendor/firmware`. Mount `modem` read-only only.
- Userdata uses fscrypt v2 with **hardware-wrapped keys** (`wrappedkey_v0`) and metadata encryption. Adopted SD storage adds dm-crypt with a key under `/data/misc/vold/`. Linux cannot decrypt either offline. See [TB371FC-6.12 research note](https://github.com/cyjin-yl/TB371FC-6.12/blob/main/docs/research/sd-adopted-storage-and-tee-keys-20261218.md).
