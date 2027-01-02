# Pitfalls

Each entry says what happened, why, and what to do. The details are in the linked notes, which are in TB371FC-6.12 unless another repository is named.

## Display

- **The first msm modeset leaves the panel black with the backlight on.** The cure is an fbdev blank/unblank cycle about 2 s after the msm driver binds. The devboot `init` does this, then touches `/run/display.done`; anything that takes KMS must wait for that file. Doing our own quick KMS off/on instead left the panel black. (`docs/research/direct-abl-boot-20261216.md`)
- **msm's fbdev (`msmdrmfb`) cannot be mmapped** ("Framebuffer is not in virtual address space"). Draw through KMS dumb buffers, or through `simplefb` before msm loads. msm takes over `fb0` from simplefb about 2.5 s into boot.
- **Changing the refresh rate or resolution must not flash.** Android switches seamlessly. A full modeset flashes, and on the 6.12 port it also broke touch and pen until the panel followed the new timing. The fix is the seamless refresh path with stock timings (`0035`, `0038` patches; `docs/research/gnome-display-r36-20261216.md`).
- **Garbled screen after timing changes** came from DSC and timing state that did not match the panel. The fix was to compare against Android's dumped timings for every mode, not guess.

## Touch and pen

- **Touch and pen must follow the panel** (DT `panel = <&panel>`, the panel-follower link). Otherwise they die after a blank, screen off or suspend, and stay dead until a reload. (`0036` patch)
- **Pen reporting depends on the refresh rate.** Android keeps the pen working at every rate, so the kernel handles the rate/pen interplay. A user-space daemon reacting late made the pen stop until much later; that state machine belongs in the kernel. (`0037`, `0038`; `docs/research/nt36523-pen-protocol-20261216.md`)
- **Touch axes**: from mainline patch 0079 on the driver turns them itself (`touchscreen-swapped-x-y`, `touchscreen-inverted-x`), and a matrix on top would turn them twice. Kernel and boot menu must match: build the menu from `tools/tb-bootmenu` of the same tb371fc-mainline commit. For older kernels: one `LIBINPUT_CALIBRATION_MATRIX` udev rule (`rootfs/peripherals-overlay/etc/udev/rules.d/90-tb371fc-touch.rules`). The boot menu reuses the same file instead of copying numbers.

## Power, keys, lid

- **By default the power key shut the system down.** Map it to suspend and screen-off as Android does. (`docs/research/gnome-power-button-20261217`)
- **"Charging" flickered in GNOME** while the battery charged. The gauge's discharge flag follows the momentary current. Take the charge state from the charger instead (`0041`).
- **GDM automatic login keeps the keyring locked.** GDM never sees the password, so programs cannot reach their stored passwords. For tests without a login, use lingering user units and a Wi-Fi password stored for the system (2026-12-24).
- **The power key's behaviour is not in a fresh root.** On the 6.12 root it was set by hand: GNOME's `power-button-action` = `nothing` in the user's dconf, plus the `tb-powerkey` user service (short press toggles the screen). A newly built Fedora root has neither: `build.sh` enables only system units (`etc/systemd/system/tb-*`), not user units (`etc/systemd/user/`, which need `systemctl --global enable`), and a per-user gsettings value is never in the image. Put a desktop default into the image (a `glib-2.0/schemas/*.gschema.override` or a dconf system db), not into one user's settings.
- **The SoC sees no lid switch.** The keyboard cover's magnet is seen through the hall/proximity sensors, which sit behind the sensor DSP (SLPI). The kernel driver `qcom-ssc-lid` (mainline patch 0081) asks the DSP and reports `SW_LID`. Whether the cover is attached is a different signal, from the cover's own controller.

## Clocks, power domains, NPU

Observed on the tablet on 2026-12-23 unless marked otherwise. Details are in [npu.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/npu.md).

- **Stopping the NPU firmware resets its clock controller.** After a PAS shutdown, the PLL and CRC registers read 0, and the next start failed with `npu_cc_pll0 failed to enable`. Values written only at probe are lost. The clock driver must configure the PLLs again in `prepare`, and clocks and GDSC must go off before the PAS shutdown.
- **Do not dump a regmap in debugfs while its block may be unpowered.** The tablet hung during a command that dumped the NPU clock controller and Q6SS registers with the NPU off, then reloaded the driver. Which of the two caused it is not isolated. Do neither; reboot to test a new clock driver.
- **`qcom_scm_pas_supported()` returns 0 for every image on this TrustZone**, even for the ADSP and CDSP that are running. Do not use it as a check.
- **Do not enable a device tree node that has no driver in the image** (from source, not measured). It keeps `sync_state` of its interconnects and power domains from running, so the boot votes stay.
- **QEMU has no caches: it cannot show a missing cache clean.** A second processor starts with its caches off. Under XNU it read a stale page-table address, and only the tablet stopped there. The same holds for any device that reads memory without snooping. Look for the clean in the source before the first run on the tablet.
- **A cut dyld shared cache can empty Objective-C protocols.** The cache has one canonical definition of each protocol, in any one image. When that image is cut, the protocol has no methods for all others, and a program ends with `unrecognized selector`. See UniXNU's `ROUTE_A_MACOS_METAL_BUNDLE.md`, "A protocol without methods".
- **Keep dyld's patch table when a shared cache is rebuilt.** Every Mac Catalyst program needs it, and ends at its start without it.
- **Without a Secure Enclave, macOS drops a new account's password.** Open Directory first makes a credential there; when that fails, nothing is stored. Check with `dscl . -authonly`, not by the account's existence.
- **Ending Setup Assistant logs the user out.** Tell them first.
- **macOS accounts must lie on APFS.** With `/private/var/db/dslocal` on a tmpfs, `opendirectoryd` accepts the right password and then crashes in its secure token step. `/etc/pam.d` must be there too.
- **loginwindow ends a session that lacks one of four programs.** launchd must be able to start Finder, SystemUIServer, Control Center and MenuBarAgent. The log says `Failed to launch quorum of system applications`; `log show` with the subsystem `com.apple.loginwindow.logging` shows it.
- **XNU's timer must use GIC Group 1 on this board** (confirmed on the tablet, 2026-12-30). Group 0 belongs to EL3, so a Group 0 FIQ would never arrive.

## Boot images and `recovery_a`

- **The last 64 bytes of `recovery_a` are the AVB footer** (in the last 4 KiB block). Persistent settings go in the block before it (`size − 8192`), and only if that block is empty or already ours (magic + CRC).
- **The bootloader appends `androidboot.serialno`** and other identifiers to the cmdline. Never commit `/proc/cmdline`, raw dmesg or a cmdline read back from the device.
- **Images that bundle the stock recovery or its DTB are device-local** (they carry the serial).

## Missing microSD after a warm restart

On 2027-01-02 an Android → Linux 7.3.11 recovery restart reached the
SDHCI host at `8804000.mmc` but the SR256 failed with `-84 writing Cache
Enable bit`. The following `-84 whilst initialising SD card` left no
`mmcblk0`. A second probe at the same capabilities also failed. This
sequence precedes filesystem discovery and the reading of `bootmenu.once`.

With SDR104 and DDR50 masked, the same card negotiated SDR50, 100 MHz,
four data lines and 1.8 V signalling. A read-only exFAT read of the
38,699,008-byte v83 image matched its Android SHA-256. The command and
data CRC counters stayed at zero. Mainline board patch 0098 applies
the mask before initialisation. A loss of timing margin on the BH201
link is a hypothesis. The error occurred before entering macOS.

Three warm recovery restarts and two macOS v83 → recovery restarts
then passed the same read and CRC checks with debug enabled. v83
predates the UniXNU shutdown changes. The [recovery results and USB
rules](https://github.com/cyjin-yl/tb371fc-mainline/blob/3315bfee9475a4ac3659375cdb7acc9352ae0d90/docs/debugging.md#recovery-and-com-checks)
cover both serial USB identities used during these transitions.

Record the previous OS, the first MMC error, `mmc0/ios`, `mmc0/err_stats`
under debugfs and a known-file checksum after each restart. Inspect the
card and host before trying a remount. Never rebind a live block device.
Keep VMMC (card supply) distinct from VQMMC (signalling).

## Wi-Fi falls off the network every 30 seconds

On macOS 27.3 v83, `networksetup -listallhardwareports` reported
Ethernet on `en1` and Wi-Fi on `en2`. The script in `out9` checked
`en0` and retried association even with a working link. Check the
hardware port, driver association and DHCP address independently.
Avoid logging scan lists or network names.

On 2027-01-02 the [updated Wi-Fi loop](https://github.com/cyjin-yl/UniXNU-tb371fc/blob/15068db2a10865a66fc70dd7269ce027880a2e22/package/MacRelay/README.md#wi-fi-selection-and-recovery)
recovered from a disconnected state on the tablet. The driver recorded
one link-up and no link-down events over the next eight minutes.
Turning Wi-Fi off for nine seconds produced the expected link-down.
After switching it back on, `en2` had a lease at the seven-second
check and two HTTPS requests passed certificate verification.

## Android storage (before giving the SD card to Linux)

- **Adopted SD storage cannot be read from Linux.** It is dm-crypt plus fscrypt v2 with hardware-wrapped keys bound to the TEE and the lock-screen credential. Export data from the running, unlocked Android.
- **Many package operations together on the SD card hang the framework.** Uninstalls and moves, combined with a large copy, saturated the card. installd blocked, system_server was restarted by the watchdog, and afterwards the adopted volume showed `unmountable`, because the old dm mapping was still held. A clean reboot fixes it. Run one package operation at a time, from a host over adb.
- **`pm move-package` fails with "Move only supported for modern cluster style installs"** when the app's code dir has no `oat/`. Create an empty `oat` dir (owner `system:install`, mode 771, context `apk_data_file`) and retry.

(All in `docs/research/sd-adopted-storage-and-tee-keys-20261218.md`.)

- **Streaming root-only data off the tablet: `adb exec-out su -c 'tar …'` manages about 6 MB/s**, because Magisk relays the root shell's output. Pipe it into `toybox nc -l -p PORT` on the device and read it through `adb forward tcp:PORT tcp:PORT` on the computer (`ncat --recv-only`): about 35 MB/s over the same USB link. On the computer, check a tar stream with `tar -t`. It fails on a truncated archive.

- **Files written to the card from Android can vanish at reboot.** The tablet's Android mounts exFAT with a legacy vendor driver (`[EXFAT]` in dmesg). It writes directory changes to the card only when the *last* mount of the partition goes away; `sync` doesn't flush them. vold keeps its own mount of the card (`/mnt/media_rw/…`), so a file written through a second mount stays in the cache, and the reboot drops it. A boot entry written this way was missing at the next boot. Release vold's mount first (`sm unmount public:179,1`), mount, write, unmount, `echo 3 > /proc/sys/vm/drop_caches`, then mount again and check the files are there.
- **`adb exec-in … dd of=/dev/block/…` can lose the last short block.** Writing an image this way left the final 1 MiB unwritten. Read back and compare; rewrite the tail from a file pushed to the device (`dd … seek=`).
- **toybox `grep` doesn't find `AVBf` in binary data.** Check the AVB footer with `tail -c 64 PART | head -c 4`.

## Root filesystems

- **Fedora merged `/usr/sbin` and `/usr/local/sbin` into `bin`** (they are symlinks). Copying an overlay that has a real `usr/local/sbin` directory with `cp -a` fails ("cannot overwrite non-directory"). Merge with `tar … --keep-directory-symlink`.
- **A plain `fedora` container has no systemd.** Run `systemctl enable` and `systemd-hwdb update` inside the new root with `chroot`. `hwdb.bin` can't be written in a container ("Function not implemented"), and `systemd-hwdb-update.service` builds it on first boot.
- **No `pd-mapper` daemon.** The kernel has the protection-domain mapper (`CONFIG_QCOM_PD_MAPPER`, since 6.11). Fedora 45 doesn't package the daemon.
- **Fedora compresses `linux-firmware`** (`.xz`). The kernel needs `CONFIG_FW_LOADER_COMPRESS_XZ` (and `_ZSTD`), or it finds none of it.
- **Building without weak dependencies drops `systemd-pam`, and GDM shows only a black screen.** Fedora's `system-auth` loads `pam_systemd` with a leading `-` (skip if missing), so nothing fails at login. The greeter gets no logind session and no user D-Bus: the journal shows `gdm-wayland-session: Unable to run session message bus` six times, then GDM gives up. A sign: the audit line `grantors=` for `gdm-launch-environment` has no `pam_systemd`. List recommended packages explicitly (`packages-*.txt`); `build.sh` now checks for `pam_systemd.so`. An audit of everything the first Fedora root skipped also found GNOME's interface fonts, ibus, ffmpeg for Firefox, libcamera's IPA modules and cracklib's dictionary missing.
- **Without a working clock, rpm rejects packages signed after the clock's date as BAD.** Linux can't read the tablet's RTC yet, so systemd starts at its built-in minimum date. `rpm -U` of a newer update then fails with `signature … BAD`, not `NOKEY`. Set the time first (`date -s`, or NTP once Wi-Fi is up). The same 1970 start breaks GNOME Software: its check at login runs before NTP has synced, TLS rejects every certificate, and it reports that it could not check for updates recently (`gsettings get org.gnome.software check-timestamp` stays 0). `pkcon refresh` works once `timedatectl` shows `System clock synchronized: yes`. The real fix is the RTC: `rtc-pm8xxx` reads 1970 because the PMIC counter is owned by the secure world and Android keeps the offset elsewhere.
- **GDM black, `Page flip failed: drmModeAtomicCommit: Argument list too long` (E2BIG) flooding the journal (6.12 kernels):** the panel is 2944 pixels wide, wider than one SSPP line (`max_linewidth` 1880), so the plane is split in two. 6.12's DPU splits it as multirect on one SSPP, which rejects UBWC (tiled, compressed) framebuffers, and mutter's commits with the UBWC modifier fail. 7.3's virtual planes (`dpu_use_virtual_planes`, on by default) give each half its own SSPP and take the UBWC buffer (seen: modifier `0x0500000000000001`, sspp_8 + sspp_9, no failed flips). On 6.12 only, `MUTTER_DEBUG_USE_KMS_MODIFIERS=0` (Weston: `WESTON_DISABLE_GBM_MODIFIERS=1`) works around it at the cost of uncompressed scanout; the Fedora build no longer sets it.
- **A board quirk bit can collide with a flag a newer kernel adds.** The 6.12 board patch defined `DSI_PHY_7NM_QUIRK_TB371FC_CLK_CFG0` as `BIT(5)`; 7.3 added `DSI_PHY_7NM_QUIRK_V7_2` on the same bit. The series applied and built cleanly, but 7.3 programmed the SM8250 DSI PHY as a V7.2 (3 nm) PHY: backlight on, panel black. A register dump of both kernels (`/sys/kernel/debug/dri/0/kms`, the DSI PHY blocks) showed `VREG_CTRL_0/1` 0x56/0x19 and `CMN_CTRL_4` 0x04, the V7.2 branch's values. Keep board flags on high bits (`BIT(31)` now) and run `tools/bitcheck.py` from tb371fc-mainline after a rebase: it reports macros our patches add that share a bit with a sibling.
- **Weak dependencies stay on in the booted system, but never pull in GPU stacks for other vendors.** The build skips them and lists what it needs; the installed system keeps Fedora's default, because skipping them is what broke GDM. A plain `dnf install btop` then also installed `rocm-smi` (AMD GPUs; recommended by btop). The image's `dnf.conf` excludes `rocm*`, `hip-*`, NVIDIA and Intel GPU packages; an excluded weak dependency is skipped. Note that dnf can't remove a package it excludes ("Nothing to do"); remove one already installed with `rpm -e` if nothing requires it (`rpm -q --whatrequires`).
- **Cameras need three things from the root besides the kernel.** (1) `TAG+="uaccess"` on `SUBSYSTEM=="dma_heap"`: libcamera's soft ISP allocates from `/dev/dma_heap`, which is group `video` by default, and the desktop user is not in it, so GNOME Snapshot reports no camera. Use uaccess, not group membership. (2) A tuning file per sensor in `/usr/share/libcamera/ipa/simple/` with `BlackLevel: blackLevel: 4096`: libcamera has no sensor helper for HI-1339 or S5K4H7, does not subtract their pedestal (64 at 10 bits), and the picture is grey. (3) `libcamera-ipa`. (1) and (2) are in the TB371FC-6.12 overlay, with neutral colours. Run `sudo tb-camera-files` once on the tablet: it reads the colour matrices and the register tables from the stock vendor partition (read-only) and writes the tuning files to `/etc/libcamera/ipa/simple/`, which libcamera reads first.
- **The kernel sets the clock back to 1970 after systemd has moved it forward, and offline updates then fail.** `rtc-pm8xxx` is a module, so rtc0 registers during udev coldplug, after PID 1 has already advanced the clock to its built-in epoch. With `CONFIG_RTC_HCTOSYS=y` the registration sets the system clock from the PMIC counter (`setting system clock to 1970-01-09…`). A GNOME Software offline update runs at that point, before any network: rpm sees every package signed in the future and fails with `Failed to read package header from file …` (`Rpm transaction check failed`). The same files check fine (`rpm -K`) once chrony has synced. NTP can't fix this, because offline updates run without a network. Fix: keep the wall-clock offset to the PMIC counter, as Android's time daemon does. The counter keeps running through power-off. TB371FC-6.12 overlay `tb-rtc-offset`: `restore` early in boot (before `time-set.target` and `sysinit.target`, after rtc0's own `hctosys`), `save` once chrony reports sync. Leave the RTC itself alone: the secure world owns it, and an SDAM offset cell would mean writing PMIC memory nobody has mapped.
- **Kernels before image `sel1` (2026-12-25) are built without SELinux.** Fedora's root from this repository is still configured with `SELINUX=disabled`.
- **The first start with SELinux after starts without it relabels the whole root.** Fedora's `selinux-autorelabel-mark.service` creates `/.autorelabel` on every start with SELinux off. The next start with it on then labels every file before network and desktop exist, and restarts by itself. On an SD card this takes long and looks like a hang. Label the root beforehand on the running system (`setfiles`), then delete `/.autorelabel` before the restart (read in Fedora's unit and script). Seen on the tablet on 2026-12-25: 2 min 33 s of black text screen, although the root had been labelled. The restart after it goes through the boot menu, so the tablet lands in whatever its default is; the drop-in `50-tb371fc-relabel.conf` in tb371fc-mainline asks for Fedora once.
- **`ausearch -ts boot` misses the first seconds on this tablet.** It goes by the time, and the clock is wrong until the RTC offset is applied. Use `journalctl -b _TRANSPORT=audit`. An empty list from `ausearch` had said that SELinux was ready for *enforcing* when it was not.
- **Without a systemd initramfs, `/run/lock` belongs to whoever needs it first.** Here that was LVM's service, so the directory got LVM's SELinux label and `alsactl` was refused. Make such directories before `switch_root`.
- **`qcom_smd_qrtr ... invalid ipcrouter packet` need not be a bad packet.** The kernel says the same when the socket it is for has just been closed. Patch 0084 tells the two apart.
- **A tablet that leaves the network after 15 minutes at the login screen is asleep, not frozen.** GDM suspends it, on a charger too. Power key or cover wake it.
- **GitHub refuses empty release assets** (HTTP 400 "Bad Content-Length"). Delete empty files before uploading.

- **An interrupted dnf transaction leaves its triggers unrun.** A reboot during a large install (here `@workstation-product-environment`) left new GSettings schemas uncompiled: GNOME Software, Calculator, Clocks, Contacts and Calendar aborted at start (`Settings schema … is not installed`), and ibus could not use its engines (no Chinese input). Rerunning the same install does not help, since triggers only fire for files the new transaction touches. Check with `dnf5 history list` (and `gsettings list-schemas` against the XML files), then run the triggers once: `ldconfig; glib-compile-schemas /usr/share/glib-2.0/schemas; gtk-update-icon-cache` per theme; `update-mime-database /usr/share/mime; update-desktop-database; fc-cache -s; systemd-sysusers; systemd-tmpfiles --create`. Then restart the session (or at least `ibus restart`). Never reboot the tablet while the user's package manager runs: check `pgrep -x dnf5` first.

## Workflow

- **An unattended test passes only on a report from the booted system.** A script that waited for the tablet to come back to Android reported success while the boot menu had fallen back to Android. Require the system's own report file (`logs/boot-*.txt` on the card).
- **One test owns the tablet at a time.** Two queued unattended tests (a Fedora boot and a kernel test) both flash `recovery_a` and reboot; take an exclusive lock (`flock`) before either touches the device.
- **Wait on events, not sleeps:** use `adb wait-for-device`, boot-completed properties, or files such as `/run/display.done`.
- **A host crash mid-build leaves truncated `.cmd` files** that stop a later build with `unterminated call to function 'wildcard'`. Move aside every build output written in the minute before the crash (`find -newermt … ! -newermt …`) and rebuild: make regenerates them.
- **Card systems get their modules only from the ramdisk.** Pack all of them (`ALL_MODULES=1`, about 18 MB compressed) for a general-purpose root; the curated set lacks btrfs, and the root can't mount.
- **A tool that packs images must wait for the build to finish.** A stale binary was packed once because the build was still running.
- **Overloading a shared build host took it down once.** Keep concurrent heavy jobs low and use `nice`.
- **Porting a patch series to a newer kernel: check statically before you build.**
  - `patch` applies hunks with fuzz, and a fuzzed hunk can land inside the wrong function. In the 6.12 → 7.3 import, five did, and some would have compiled.
  - A full build also shows only a few errors per run.
  - Run two checks first; tb371fc-mainline has both tools:
    - `tools/hunkcheck.py`: for each function or struct, checks that every line the series adds is still in that same function or struct.
    - `tools/syncheck.sh`: runs `-fsyntax-only` with the kernel's own compiler command over every touched file, in parallel.
  - Together they found every porting problem in that import in one pass.
- **WCD9380 on SM8250: never leave `ADC1 Switch` and `ADC2 Switch` on together.** Both use SoundWire port 1, whose slot holds one channel, so the first microphone turns into full-scale noise. ALSA restores a forgotten switch at every boot, so the UCM profile has to switch it off. Test a new image with `tools/mic-selftest.py` of tb371fc-mainline: it plays four soft tones and measures each microphone (2026-12-25).
- **UCM must not hardcode PCM numbers.** They follow the order of the DT's dai-links and changed between kernels (the mic front end was PCM 2 on 6.12, PCM 1 on 7.3). One missing PCM makes PipeWire mark the whole UCM profile unsupported: the speakers vanish too, and only "off" and "pro-audio" are offered. Use `${find-device:type=pcm,stream=capture,field=id,regex='^MultiMedia2'}`. To see why a profile is rejected: `spa-acp-tool -c 0 -vvv info` as the desktop user.
- **Everything a root needs must be in the overlay, symlinks included.** The UCM card link `conf.d/sm8250/TB371FC.conf` was made by hand once and never committed; the first freshly built root had no UCM at all.
- **Enabling a new SoC block can steal a board pin.** The SoC `.dtsi` default pin states often mux every bus of a block. On 7.3 the cameras enabled both CCIs, and CCI1's unused bus 1 muxed GPIO108, the keyboard cover's wake line: the cover's driver failed with -EINVAL and the cover was dead. Claim only the pins of the buses the board uses (`pinctrl-0 = <&cci1_i2c0_default>`) and disable the rest. To find it: `dmesg | grep 'probe with driver'`, then `/sys/kernel/debug/pinctrl/*/pinmux-pins` shows who owns the pin. (tb371fc-mainline `patches/tb371fc/0009`)
- **`qcom_geni_serial` needs an `hsuart` alias** for every non-console UART (`hsuart0 = &uart6;`). Without it the UART fails with `Invalid line -19` and Bluetooth never appears. It looks like a leftover but is required. (tb371fc-mainline `0010`)
- **After a kernel move, compare what is bound, not only what is deferred.** `devices_deferred` lists drivers waiting on a supplier; a probe that failed outright shows only in dmesg. tb371fc-mainline `tools/compatcheck.py` compares which DT nodes each build can drive.
- **The front camera needs its register tables in the firmware set.** The HI-1339 driver loads `hi1339/tb371fc-init.bin` (1984 registers) and `hi1339/tb371fc-modes.bin` (the two modes), cut from the CamX sensor module on the tablet: `sudo tb-camera-files` there, or tb371fc-mainline `tools/extract-firmware.sh` over adb for the boot ramdisk. Both module builds (txd, ofilm) give the same init table. The back camera and its focus motor work without files, from public tables. Without the two files `cam -l` still lists the camera, but it never streams. libcamera also needs `libcamera-ipa` (the soft ISP) and each sensor's `get_selection` (pixel array and crop): without them it warns and guesses.
- **Never toggle kernel config options for a debug run.** Any config change rewrites `autoconf.h`: the whole kernel rebuilds and ccache misses (1.5–2 hours instead of minutes). Keep debug features built in and switch them on the command line (`CONFIG_ARM64_PSEUDO_NMI=y` + `irqchip.gicv3_pseudo_nmi=1`; lockup detectors).
- **An adb server started inside a `flock` holds the lock forever.** `adb` forks a background server that inherits every open fd, including the lock's, so the next test waits on the lock indefinitely. Close the lock fd for adb (`adb … 9>&-`), or start the server before taking the lock.
- **`console=ttyGS1` needs the configfs console attribute.** `CONFIG_U_SERIAL_CONSOLE=y` alone registers nothing; write `1` to `functions/acm.GSn/console` before linking the function. Stock Android reserves no ramoops region, so this USB console is the only record of a hard hang.
- **Hangs under heavy load on 7.3.4 to 7.3.9 are solved in 7.3.10** ([the cause](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/hang-testing.md#the-cause)). What they looked like, for the next one: a CPU stuck on a bus access. They are not ASPM (`pcie_aspm=off` hangs the same way) and not cpuidle (`cpuidle.off=1` hangs too). The stuck CPU ignores even a pseudo-NMI, so it is inside one MMIO access or firmware call, not spinning on a lock. Don't carry `pcie_aspm=off` or `cpuidle.off=1` as fixes. Name the device with MMIO tracing (`CONFIG_TRACE_MMIO_ACCESS` + `trace_event=rwmmio:*` + `rcupdate.rcu_cpu_stall_ftrace_dump=1`). Method and evidence: tb371fc-mainline `docs/debugging.md` ("Method: chasing a hard hang").
- **A hard hang loses unsynced writes and can leave a half-installed dnf transaction.** Missing or zero-length files followed (the NetworkManager Wi-Fi plugin, so no Wi-Fi). Afterwards, check `dnf history` for a transaction still marked "Started", then reinstall its packages from `/var/lib/dnf/offline/packages` or the cache (`rpm -Uvh --replacepkgs --replacefiles`), check them with `rpm -V`, and run `flatpak repair`. Never force a restart while dnf5 or PackageKit is running.
- **Keep changes reproducible:** every kernel change that stays goes through source and a compiled build, never a hand-patched binary.

- **Pick the test kernel by what the test needs.** The 6.12 images (for example r52) boot the Fedora 45 card, but the panel stays dark. They are only good for headless checks from the serial shell. An A/B test that the user runs on screen (camera, Firefox, the software store) needs two 7.3 builds that differ in one thing. A 6.12 boot for such a test wasted a round on 2026-12-20.
- **Do not unbind a driver while userspace holds its device.** Unbinding `qcom-camss` while WirePlumber had `/dev/video*` open crashed the kernel: CameraManager oopsed in `v4l2_ioctl` (use after free). The oops also used up the ftrace buffer, so the later hang dump came out empty. To take a driver out of a test, keep it from loading at boot (`module_blacklist=` on the cmdline), not with a runtime unbind.
- **A coloured message at boot is not always a fault, but trace it before you hide it.** Of 1178 kernel warnings per boot, some were real mistakes in our device tree (a PMIC that does not exist, missing PCIe PHY supplies), some were kernel bugs, the rest normal events logged as errors. The table of causes: [mainline debugging.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/debugging.md#coloured-messages-at-boot).
- **Ask the user exactly what they did during a test.** A "pure CPU load" run turned out to include a desktop login, Firefox and Flathub updates, and the conclusion drawn from it was wrong. Run controls unattended, with nothing else going on, or write down the user's actions with timestamps.

- **Check that the console really prints after changing a console parameter.** `u_serial.console_buf_kb=16384` asked `kfifo_alloc` (kmalloc) for 16 MiB. kmalloc's limit is 4 MiB, so the allocation failed, and the gadget console printed nothing. A whole hang (ml12i) was lost. The patch now allocates the FIFO with `kvmalloc`. After every boot, write a marker to `/dev/kmsg` and check that it reaches `console.log` before asking the user to reproduce.

- **The SD card is lost after suspend on images older than `sd1` (2026-12-23).** `mmc0: error -84 doing runtime resume`, `card removed`, then the tablet is black and unresponsive, which looks like a hang but is not one. On those images mask `sleep.target` and `suspend.target` and do not press the power key. Fixed by switching the SD redriver supply (GPIO 75) together with the card instead of holding it high (tb371fc-mainline patch 0026, `docs/debugging.md`). The general lesson: a supply that a hog keeps on is never reset, and the first real power cycle may be the first suspend, days after the hog was added.
- **Check for running installations before you reboot someone's tablet.** A reboot for a new image cut off a Flatpak runtime import on 2026-12-23; the user only saw that the runtime "cannot be installed", without any error. Large imports take more than a minute on the SD card. `tools/flash-from-fedora.sh` in tb371fc-mainline checks rpm and Flatpak.

- **Read a vendor SDK's licence before downloading any part of it.** Qualcomm's QAIRT archive is reachable without a login, but its licence says that downloading is acceptance. The owner decides that, not the developer.

## Privacy and licensing

The following are never committed, to any repository:

- serial numbers, Wi-Fi SSIDs and BSSIDs, Wi-Fi passwords, Bluetooth addresses, camera serials, remote-access tokens, the device PIN;
- vendor firmware (ADSP, Venus, NPU, Wi-Fi, touch, amplifier `.cnt`, CamX), and ramdisks or images that contain it.

Extract these from your own tablet's partitions at build or run time.
The XNU image linked with Apple's corecrypto is not published.

## Never benchmark writes on the whole card

On 2026-12-23 a random-write test on `/dev/mmcblk0` destroyed the boot partition while the system ran; the next boot offered only Android. Test writes on a file. Recognising and repairing it: [debugging.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/debugging.md#boot-menu-shows-only-android-the-cards-boot-partition-is-damaged).

## Calls into the secure world

- **Go through `qcom_scm`, never `arm_smccc_smc()` directly.** A call can return 1, "interrupted", and has to be resumed. A test that dropped one hung the whole tablet on 2026-12-24.
- **Align an image to 2 MB, and share whole blocks of 2 MB.** Loading a secure program from a SHM bridge that ends with the image is refused with -2 and second value -47; with 2 to 4 MB more it loads. If it does not start at a multiple of 2 MB, it is refused in about half of the tries with -22 and code -1. Load it at boot: later 10 MB of contiguous memory are hard to get ([fingerprint.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/fingerprint.md)).
- **The secure world does not ask for a service that nobody has registered.** The program just fails. So "it asked for nothing" proves nothing until the listeners are there; a listener that only logs and refuses shows what is wanted. Never offer RPMB (0x2000) in a test.
- **The lens driver needs the 1.8 V rail of its bus, not only its own supply.** On this board L5C pulls up the camera I2C buses. With only the 2.8 V motor supply on, the bus times out (`master 0 queue 0 timeout`), and it works by accident while a camera runs. Name both supplies in the device tree (patches 0071 and 0072).
- **The node name of a thermal zone must stay under 20 characters, `-thermal` included.** One name that is too long makes the whole ADC monitor fail to probe, with every zone on it.
- **A build script that goes on after a failed build packs the old kernel.** Let the packing step run only if the build step returned 0, and compare the hash of the image with the build log.
- **Under UEFI with Secure Boot, build the ramdisk and the command line into the kernel.** Both come from outside of the signature otherwise, and our UEFI drops the command line. The kernel then holds firmware, so it is as private as a boot image.
- **After kexec, pins stay as the last kernel left them.** Our kernel parks the SD card pins at 2 mA when idle. A second kernel whose device tree sets no active state for them lost the card (`tuning execution failed: -5`). Give it a device tree with patch 0085.
- **fwupd says "secure boot: Not found" when `efivarfs` is not mounted.** systemd mounts it only if the kernel has it built in (`CONFIG_EFIVAR_FS=y`).
- **What the screen shows is not proof of what started.** A menu that came up again looked like a first UEFI start, but it was the normal kernel. Read `uname -r` and `/sys/firmware/efi`.
- **A kernel that prints nothing may be running well.** Read the registers with the monitor of QEMU: a program counter in the kernel's range means that only the console is missing. `memsave` of the buffer at `log_buf` gives the log, also after a panic.
- **If an emulated GPU seems to hang, count before you wait.** The number of pixels, the instructions for each and the time of one (`gdb -p`, a few samples) show in a minute whether it hangs or is slow, and where. Ours copied 3 KB for each shader instruction and did each 2x2 quad four times.
- **A root login on USB serial makes every shutdown about a minute slower.** `login` and `bash` ignore SIGTERM, so systemd waits for its timeout. Remove such a debug shell after use; the gaps in `journalctl -b -1 -o short-monotonic` show the unit.
