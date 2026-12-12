# Building the tutorials in Docker

The tutorials in this repository are Zephyr applications for the **STM32F769I-DISCO**. You do not need to install Zephyr, the Zephyr SDK or any Python packages on your computer. Everything runs in one Docker container, and your copy of the repository is mounted into it. You edit files on your computer with any editor, and you build them in the container.

| Pinned in the image | Version |
|---|---|
| Base image | Ubuntu 24.04 |
| Zephyr | commit `26603cefaf41` (3.7.99, the tree the tutorials were written against) |
| Zephyr SDK | 0.16.8: the `arm-zephyr-eabi` toolchain plus host tools (OpenOCD, QEMU) |
| west | 1.3.0 |
| Zephyr modules | `cmsis`, `hal_stm32` |

In the commands below, replace **`<project_name>`** with the tutorial folder you want to build: `01_binary_semaphores`, `02_counting_semaphores`, `03_mutexes`, `04_event_groups`, `05_task_notifications`, `06_message_queues`, `07_deadlock` or `08_priority_inversion`.

## 1. Install the prerequisites

| Host | Install |
|---|---|
| Linux | Docker Engine with the Compose plugin, and git |
| macOS | Docker Desktop, and git |
| Windows | WSL 2 with Ubuntu, Docker (Docker Engine inside Ubuntu, or Docker Desktop with WSL integration), git, and [usbipd-win](https://github.com/dorssel/usbipd-win) for flashing |

**Windows:** run the commands in this guide in the **Ubuntu (WSL) terminal**, and clone the repository into your WSL home directory (for example `~/src`). Builds there are much faster than on `C:\`, and flashing from the container only works there. A clone on a Windows drive used from PowerShell also builds, but the container then runs as root, and flashing has to be done from Windows.

## 2. Get the code and start the container

```bash
git clone https://github.com/madhawapolkotuwa/RTOS_Synchronization_primitives_with_zephyr.git
cd RTOS_Synchronization_primitives_with_zephyr
docker compose run --rm zephyr
```

The first run builds the image. That takes 10–20 minutes, depending on your connection, and the image needs about 4 GB of disk space. Later runs start in a few seconds. You get a shell in the repository folder:

```
zephyr@...:/workspace/apps/RTOS_Synchronization_primitives$
```

The shell runs as a normal user that has your user ID, so files the build writes into the repository belong to you. Type `exit` to leave. The container is deleted, but your files and the compiler cache are kept.

## 3. Build a tutorial for the STM32F769I-DISCO

In the container, run:

```bash
cd <project_name>
west build -p always -b stm32f769i_disco
```

Or with CMake:

```bash
cd <project_name>
cmake -S . -B build -G "Ninja" -DBOARD=stm32f769i_disco
cmake --build build
```

Both commands write the firmware to `<project_name>/build/zephyr/` (`zephyr.elf`, `zephyr.hex`, `zephyr.bin`). That folder is part of your copy of the repository, so your computer can see it too. `-p always` (pristine) rebuilds from scratch. With CMake, delete the `build` folder to get the same effect.

**Tutorial options.** To change an option for one build, without editing `prj.conf`, add it to the command:

```bash
west build -p always -b stm32f769i_disco -- -DCONFIG_APP_DEMO_POOL=y
cmake -S . -B build -G "Ninja" -DBOARD=stm32f769i_disco -DCONFIG_APP_DEMO_POOL=y
```

**Menuconfig.** To browse and change Kconfig options interactively:

```bash
west build -t menuconfig
cmake --build build -t menuconfig
```

## 4. Flash and monitor

Connect the board's **ST-LINK USB port (CN16)** to your computer. Inside the container, `west flash` uses **OpenOCD**, which comes with the Zephyr SDK. The board's own default, STM32CubeProgrammer, cannot be redistributed in an image.  

>> recommend: [macOS, or any host without USB pass-through](#macos-or-any-host-without-usb-pass-through)

```bash
cd <project_name>
west flash                       # after a west build
west flash -r openocd            # after a CMake build (selects OpenOCD explicitly)
```

The container must be able to see the ST-LINK first. How to do that depends on your host.

### Linux

One-time setup on the host. This rule lets a normal user, including the container's user, open the ST-LINK:

```bash
sudo cp docker/99-stlink.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger
```

Unplug the board and plug it back in. Then start the container with the USB override file, build, and flash:

```bash
docker compose -f compose.yaml -f compose.usb.yaml run --rm zephyr
cd <project_name>
west build -p always -b stm32f769i_disco
west flash
```

### Windows (WSL 2)

In **PowerShell as administrator**, attach the ST-LINK to WSL. Repeat the attach step each time you plug the board in:

```powershell
usbipd list                          # find "ST-Link Debug ..." and note its BUSID, e.g. 2-3
usbipd bind --busid 2-3              # first time only
usbipd attach --wsl --busid 2-3
```

In the Ubuntu terminal, `lsusb | grep 0483` should now list the probe. Install the udev rule and flash, exactly as in the Linux section above.

While the ST-LINK is attached to WSL, Windows cannot see it: there is no `DIS_F769NI` drive and no COM port. The serial console is `/dev/ttyACM0` inside WSL. To give the ST-LINK back to Windows, run `usbipd detach --busid 2-3`.

> Docker Engine installed inside Ubuntu is the reliable choice for USB. With Docker Desktop, devices attached through usbipd may not reach containers; if `west flash` cannot find the probe, use one of the host methods below.

### macOS, or any host without USB pass-through

Docker Desktop on macOS cannot pass USB devices into a container. Build in the container, then flash from the host using either method:

- **Drag and drop:** copy `<project_name>/build/zephyr/zephyr.bin` onto the `DIS_F769NI` drive. The board programs itself and resets.

or
- **Navigate to project directory on host PC**. and Use `STM32_Programmer_CLI` to flash the board. 
- **STM32CubeProgrammer** (free download from st.com). It includes the ST-LINK driver and the `STM32_Programmer_CLI` command-line tool:

  ```sh
  STM32_Programmer_CLI -c port=SWD mode=UR -w build/zephyr/zephyr.hex -v -rst
  ```

For debugging, run OpenOCD on the host (`brew install open-ocd`, then `openocd -f board/stm32f769i-disco.cfg`), and connect the container's GDB to it:

```bash
arm-zephyr-eabi-gdb <project_name>/build/zephyr/zephyr.elf \
    -ex "target extended-remote host.docker.internal:3333"
```

### Serial console (all hosts)

Open the ST-LINK virtual COM port at **115200 baud, 8N1** with any terminal on your computer, and press the black RESET button. The port is `/dev/ttyACM0` on Linux and WSL, `/dev/tty.usbmodem*` on macOS, and `COMx` on Windows. PuTTY, `minicom`, `screen` and the VS Code Serial Monitor all work.

### Debugging (Linux and WSL)

```bash
cd <project_name>
west debug                       # OpenOCD + GDB
```

## 5. Adapting to another board

What you change depends on how far the new board is from the STM32F769I-DISCO. The Dockerfile itself never changes, and neither do the tutorial sources or the structure of `compose.yaml`.

| What | Where | When it changes | Rebuild the image? |
|---|---|---|---|
| Board name | `-b` (west) or `-DBOARD` (CMake) in the build command | always | no |
| Overlay file | `-- -DEXTRA_DTC_OVERLAY_FILE=...` (west) or `-DEXTRA_DTC_OVERLAY_FILE=...` (CMake) | the board lacks `sw0`, `led0` or `led1` | no |
| `FLASH_RUNNER` | `compose.yaml` → `build.args` | OpenOCD cannot flash the board | yes |
| `ZEPHYR_MODULES` | `compose.yaml` → `build.args` | another vendor (another HAL) | yes |
| `ZEPHYR_TOOLCHAINS` | `compose.yaml` → `build.args` | another CPU architecture | yes |
| USB rule, `compose.usb.yaml` | `docker/99-stlink.rules`, `compose.usb.yaml` | another debug probe or a serial bootloader | no |
| `image:` tag | `compose.yaml` | whenever you change a build argument | n/a |

The build arguments have defaults in `compose.yaml`. Edit the defaults there, or set the variable for a single command, for example `ZEPHYR_MODULES="cmsis hal_nordic" docker compose build`.

### Step 1: board name and aliases (every board)

Find the board name with `west boards | grep -i <name>` inside the container, or in the [Zephyr board list](https://docs.zephyrproject.org/latest/boards/index.html). Boards with several cores or variants use qualified names such as `nrf5340dk/nrf5340/cpuapp`. Use that name in place of `stm32f769i_disco`:

```bash
cd <project_name>
west build -p always -b <board_name>
```

```bash
cd <project_name>
cmake -S . -B build -G "Ninja" -DBOARD=<board_name>
cmake --build build
```

Every tutorial uses three devicetree aliases: `sw0` (the button), `led0` (the event LED) and `led1` (the heartbeat LED). Check that the board defines them in `$ZEPHYR_BASE/boards/<vendor>/<board>/<board>.dts`.

If an alias is missing, write an overlay that adds it. Put it in a `boards/` folder at the repository root, so all eight tutorials can share it, and pass it to the build:

```bash
cd <project_name>
west build -p always -b <board_name> -- -DEXTRA_DTC_OVERLAY_FILE=../boards/<board_name>.overlay
```

```bash
cd <project_name>
cmake -S . -B build -G "Ninja" -DBOARD=<board_name> -DEXTRA_DTC_OVERLAY_FILE=../boards/<board_name>.overlay
cmake --build build
```

Zephyr also finds `<project_name>/boards/<board_name>.overlay` by itself, with no extra option, if you prefer to keep a copy in each tutorial.

### Step 2: the image (only when the board is not an STM32)

Set the build arguments, change the `image:` tag in `compose.yaml` so the new image does not replace the STM32 one, and rebuild with `docker compose build`.

- **`ZEPHYR_MODULES`** lists the west projects the image downloads. Find the vendor's HAL in `$ZEPHYR_BASE/west.yml`: `hal_nordic`, `hal_nxp`, `hal_rpi_pico`, `hal_atmel`, `hal_espressif`, `hal_silabs`, and so on. Keep `cmsis` for any Arm Cortex-M board.
- **`ZEPHYR_TOOLCHAINS`**: `arm-zephyr-eabi` covers every Arm Cortex-M part, whatever the vendor. Other architectures need their own toolchain, for example `riscv64-zephyr-elf`, or `xtensa-espressif_esp32s3_zephyr-elf` for the ESP32-S3. The SDK's `sdk_toolchains` file lists the exact names.
- **`FLASH_RUNNER`**: the image makes OpenOCD the default for `west flash`. Look at the board's `board.cmake`. If it includes `openocd.board.cmake`, keep `openocd`. Otherwise set the runner you want, or set it empty (`FLASH_RUNNER=`) to keep the board's own default. Proprietary tools such as SEGGER J-Link, nrfutil and STM32CubeProgrammer are not in the image; flash from the host with them.

Some vendor HALs also need binary blobs. Espressif's radio and bootloader libraries are one example. For those, add one line to the west step of `docker/Dockerfile`, right after `west update`:

```dockerfile
 && west blobs fetch hal_espressif \
```

### Step 3: USB access for flashing

`compose.usb.yaml` passes through the raw USB devices of a debug probe. This is the same for any vendor. Copy `docker/99-stlink.rules`, replace `0483` with the vendor ID of your probe (`lsusb` shows it), and install the copy on the host. Boards that are flashed over a serial bootloader, such as the ESP32, need the serial port in the container instead. Add it to `compose.usb.yaml`:

```yaml
services:
  zephyr:
    devices:
      - /dev/ttyUSB0:/dev/ttyUSB0        # or /dev/ttyACM0; the board must be plugged in
```

The user inside the container needs access to that port. On the host, add your user to the `dialout` group, or add a udev rule as for the probe.

### Examples

**Another STM32: NUCLEO-F429ZI.** It has `sw0`, `led0` and `led1`, its `board.cmake` includes OpenOCD, and it uses the same toolchain and HAL. Only the board name changes:

```bash
cd <project_name>
west build -p always -b nucleo_f429zi
```

**Another STM32 with a missing LED: NUCLEO-F401RE.** It has one user LED, so `led1` has to be added. Wire an external LED to Arduino pin D7 (PA8) through a 330 Ω resistor, and create `boards/nucleo_f401re.overlay`:

```dts
#include <zephyr/dt-bindings/gpio/gpio.h>

/ {
	leds {
		ext_led_d7: led_d7 {
			gpios = <&gpioa 8 GPIO_ACTIVE_HIGH>;
		};
	};
	aliases {
		led1 = &ext_led_d7;
	};
};
```

```bash
cd <project_name>
west build -p always -b nucleo_f401re -- -DEXTRA_DTC_OVERLAY_FILE=../boards/nucleo_f401re.overlay
```

**Another vendor, same architecture: nRF52840 DK.** It is still an Arm Cortex-M part, so the toolchain stays the same, but the HAL changes. The DK's on-board probe is a SEGGER J-Link. In `compose.yaml`, set:

```yaml
        ZEPHYR_MODULES: ${ZEPHYR_MODULES:-cmsis hal_nordic}
        FLASH_RUNNER: ${FLASH_RUNNER-}          # empty: keep the board's default (nrfjprog)
    image: rtos-sync-zephyr:3.7.99-sdk0.16.8-nrf
```

Run `docker compose build`, then build with `-b nrf52840dk/nrf52840`. The board already defines `sw0` and `led0` to `led3`, so it needs no overlay. To flash, copy `zephyr.hex` onto the `JLINK` drive the DK shows on your computer, or use nrfutil or J-Link on the host.

**Another architecture: ESP32-S3-DevKitC.** Xtensa CPU, Espressif HAL, binary blobs, and flashing over a serial port:

```yaml
        ZEPHYR_TOOLCHAINS: ${ZEPHYR_TOOLCHAINS:-xtensa-espressif_esp32s3_zephyr-elf}
        ZEPHYR_MODULES: ${ZEPHYR_MODULES:-hal_espressif hal_xtensa}
        FLASH_RUNNER: ${FLASH_RUNNER-}          # empty: the board's own esp32 runner
    image: rtos-sync-zephyr:3.7.99-sdk0.16.8-esp32s3
    environment:
      BOARD: ${BOARD:-esp32s3_devkitc/esp32s3/procpu}
```

Add the `west blobs fetch hal_espressif` line to the Dockerfile, add `/dev/ttyUSB0` to `compose.usb.yaml` (see Step 3), and run `docker compose build`. Then build with `-b esp32s3_devkitc/esp32s3/procpu`.

The DevKitC's LED is an addressable RGB LED, not a plain GPIO LED, so it does not provide `led0` or `led1`. Wire two LEDs to free GPIOs, and map `sw0`, `led0` and `led1` in an overlay.

> The examples for the nRF52840 DK and ESP32-S3 were not built in this setup. Build each tutorial after changing the image, and expect to fix a few board-specific details. In particular, tutorial 08 measures time with `CONFIG_TIMING_FUNCTIONS`, which uses the DWT cycle counter on the Cortex-M7. Check that the new architecture supports it.

## 6. Using VS Code (optional)

Install the *Dev Containers* extension, open the repository folder, and run **Dev Containers: Reopen in Container**. VS Code uses the same `compose.yaml`, so its terminal behaves exactly like the shell above.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `west flash` ends with `Error: open failed` | The container cannot see the ST-LINK. Check that it was started with `compose.usb.yaml`, the udev rule is installed and the board was replugged, and (WSL) that `usbipd attach` was run. |
| `west flash` looks for `STM32_Programmer_CLI` | The project was built with CMake, or outside this image. Use `west flash -r openocd`. |
| `Build directory ... targets board X` | You changed the board. Build with `-p always`, or delete `<project_name>/build`. |
| CMake errors about paths under `/opt/toolchains/...` | The `build` folder was made by an older image. Delete `<project_name>/build` and build again. |
| An option passed on the command line is still active in later builds | CMake caches it. Build with `-p always`, or delete `<project_name>/build`. |
