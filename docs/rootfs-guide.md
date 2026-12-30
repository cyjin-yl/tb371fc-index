# For authors of root filesystems

What a distribution should install and configure to run well on this tablet's kernel ([tb371fc-mainline](https://github.com/cyjin-yl/tb371fc-mainline)). How the boot menu finds a system on the card is in [rootfs/README.md](../rootfs/README.md), what goes wrong is in [pitfalls.md](pitfalls.md#root-filesystems). Package names are Fedora 45's. State of 2026-12-30.

## Rules

1. **Install no kernel, boot loader or initramfs tools.** The boot menu's kernel lends its modules at `/usr/lib/modules/<release>` and its firmware at `/usr/lib/firmware/updates/<release>`. Exclude `kernel*`, `grub2*` and `shim*` in the package manager.
2. **Use the kernel's standard interfaces; add no board script where one exists.** The table below has the signal for each part. If something needs a script, it is probably a missing driver: open an issue.
3. **Publish no device files.** Sensor files, camera tables, the fingerprint program and NPU firmware come from the user's own tablet, on the tablet.
4. **Offer LVM as the default layout.** One volume per system and free space in the group, so that systems and the space for images can grow later. Install `lvm2` and name the root by `LABEL=` or `UUID=`. How, and which boot menu it needs: [rootfs/README.md](../rootfs/README.md#recommended-layout-lvm).
5. **Keep recommended packages on.** A build without weak dependencies lost `systemd-pam`, and GDM stayed black.

## Packages

| For | Install | Notes |
|---|---|---|
| Firmware | `linux-firmware`, `qcom-firmware`, `atheros-firmware` | Compressed files are fine |
| Remote processors | `qrtr`, `tqftpserv` | No `pd-mapper`: the kernel does it |
| Graphics | `mesa-dri-drivers`, `mesa-vulkan-drivers` | freedreno and turnip |
| Sound | `pipewire`, `wireplumber`, `alsa-ucm`, and the profile in [`settings/audio`](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/settings/audio) | The profile must match the kernel |
| Cameras | `libcamera`, `libcamera-ipa`, `pipewire-plugin-libcamera` | See below for access and colours |
| Sensors | `iio-sensor-proxy` **with SSC**, `libssc`, `hexagonrpc` | Fedora's own `iio-sensor-proxy` lacks SSC; [`settings/sensors`](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/settings/sensors) installs the right ones |
| Wi-Fi, Bluetooth | `NetworkManager-wifi`, `wpa_supplicant`, `bluez` | The boot image carries the Bluetooth address; no service needed |
| Clock | `chrony` | And `tb-rtc-offset` from the overlay: the RTC cannot be set |
| Login | `systemd-pam`, a keyring (`gnome-keyring`) | No automatic login: the keyring then stays locked |
| Fingerprint | `fprintd`, `fprintd-pam`, and our `libfprint` | Build it with [`userspace/libfprint-tb371fc`](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/userspace/libfprint-tb371fc). It recognises the enrolled finger; enrolling through it is untested. Leave the login by finger off until the owner has tried `fprintd-verify` with the right and a wrong finger |
| Vibration | `feedbackd` | With the udev rule from [`settings/haptics`](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/settings/haptics); feedbackd takes only devices that a rule names |
| "Device security" page | `fwupd`, rebuilt with the security checks | Optional. Fedora switches them off on ARM ([how](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/device-security.md)) |
| **On-screen keyboard** | GNOME: nothing extra. KDE Plasma: `plasma-keyboard`. Phosh: its own | Needed as soon as the keyboard cover is off |
| Chinese input | `ibus`, `ibus-libpinyin`, CJK fonts | GNOME's on-screen keyboard types through ibus |
| Root on a logical volume | `lvm2` | Its udev rules give the volume its links and its place in systemd |
| Tools | `alsa-utils`, `libcamera-tools`, `btrfs-progs`, `exfatprogs` | For testing and for the card |

## Signals of the kernel

| Part | Interface | What the desktop does with it |
|---|---|---|
| Keyboard cover off or on | input switch `SW_TABLET_MODE` | GNOME: touch mode, that is on-screen keyboard, automatic rotation and its switch in the quick settings |
| Cover closed or open | input switch `SW_LID` from the kernel driver `qcom-ssc-lid` (mainline patches 0080 to 0082); it needs the sensor files and `hexagonrpcd-sdsp` | logind, UPower |
| Rotation, light, compass | `iio-sensor-proxy` on D-Bus | Rotation, automatic brightness |
| Brightness | one device in `/sys/class/backlight` | Both backlight chips follow it |
| Battery, charger, pen charger | `/sys/class/power_supply` | UPower |
| Refresh rate up to 144 Hz | DRM modes | Display settings |
| Vibration motor | input device with force feedback (`FF_RUMBLE`) | feedbackd: `org.sigxcpu.Feedback` on D-Bus |
| NPU | `/dev/accel/accel0`; systemd's own udev rule gives access, no rule needed | [npu.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/npu.md) |

## Settings

- **On-screen keyboard (GNOME).** Leave `org.gnome.desktop.a11y.applications screen-keyboard-enabled` at `false`. GNOME Shell 51 turns the keyboard on by itself while the tablet is in touch mode and the last input came from the touch screen. With `true` it also comes up with the cover on. Read in GNOME's source, not yet tried on the tablet. Programs that do not speak Wayland's text input, such as old X11 ones, do not call it up; swipe up from the bottom edge then.
- **Login screen.** The on-screen keyboard must work there too, or nobody can log in with the cover off. GDM uses GNOME Shell, so it does. SDDM needs its virtual keyboard configured.
- **Camera access.** Tag `SUBSYSTEM=="dma_heap"` with `uaccess`; do not put users into a group. Run `sudo tb-camera-files` once on the tablet for the colours.
- **Swap.** `zram-generator-defaults` with the distribution's settings (on the tablet since 2026-12-24). Remove the overlay's older `tb-zram`.
- **Watchdog.** `RuntimeWatchdogSec=30s` in `/etc/systemd/system.conf.d/`: systemd feeds the hardware watchdog, and a hang ends in a restart. No feeder of your own.
- **Frame pacing.** The settings in [`settings/pacing`](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/settings/pacing) double the 1 % low of the GNOME desktop.
- **Closing the cover suspends on battery and locks with a charger.** `HandleLidSwitch=suspend`, `HandleLidSwitchExternalPower=lock`, as `settings/sensors` in tb371fc-mainline does. A message from the sensor DSP wakes the tablet (measured). Waking by the cover itself still needs a hand test.
- **SELinux: label the root, start permissive, then enforce.** Kernels from image `sel1` on (patches to 0083) have it; the kernels before it do not, and `SELINUX=disabled` is right for them. Label the root while you build it (`setfiles -F -r ROOT …/file_contexts ROOT`, last step), set `SELINUX=permissive`, and take [`settings/selinux`](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/settings/selinux) from tb371fc-mainline: a policy module for the sensor hub, and the start counter. The tablet itself runs *enforcing* with image `sel2` (2026-12-25); older images need the directory `/run/lock` from the root's side, or ALSA is refused its lock. Read the relabel trap in [pitfalls.md](pitfalls.md) first.
- **A way back from a root that does not start.** With `tb-boot-ok.timer` installed the boot menu counts failed starts: after two the next one runs SELinux permissive, after four without SELinux. By hand: a line `options enforcing=0`, `options selinux=0` or `options systemd.unit=multi-user.target` in `tb371fc-linux/entries/NAME.conf` on the card, from any computer. The boot menu's "Shell" gives a USB console. The whole list, mildest first: [selinux.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/selinux.md#when-a-system-does-not-start).

## Leave out

- `tb-bt-address`: the address is in the device tree now. `tb-powerkey`: GNOME handles the key. `tb-zram`: see Swap.
- Changed PAM files for the login. Keep GNOME's behaviour: its own fingerprint setting and the `authselect` feature are enough.
- GPU stacks for other vendors (`rocm*`, `nvidia*`, `intel-*`).
- Any use of `/dev/mem`, dumps of the fuses, or register maps of blocks that may be off: they can reset the tablet ([why](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/debugging.md#do-not-read-the-whole-qfprom)).

## Check before you publish

1. `systemctl --failed` is empty, and `journalctl -k -p warning -b` has only a handful of lines.
2. With the cover off: the login screen and a text field bring up the keyboard, the picture turns, the rotation switch is in the quick settings.
3. `wpctl status` shows one speaker and one microphone device with their profile, not "Pro Audio". `tools/mic-selftest.py` of tb371fc-mainline hears its tones with both microphones.
4. `cam -l` as the desktop user lists both cameras.
5. The image holds no serial number, address, Wi-Fi profile or key.
