# krmv-setup

<p align="center">
  <img src="docs/concept.gif" alt="krmv-setup in motion" width="820">
</p>
<p align="center"><em>Tokyo Night desktop · one command to install · everything else in Settings.</em></p>

My complete Arch Linux desktop in **one command**: Hyprland, a Quickshell bar with notifications, rofi, kitty,
a lock screen, an SDDM login theme and a zsh setup. Everything uses the same Tokyo Night colors and square corners.

```bash
git clone https://github.com/iskrmv/krmv-setup.git
cd krmv-setup
bash install.sh
```

Run it as a normal user (it asks for `sudo` when needed). On a fresh Arch install, run `sudo pacman -Syu` first.
Reboot afterwards and choose the **Hyprland** session in SDDM.

## Why this exists

> [!IMPORTANT]
> **I am lazy. That is exactly why this exists.**
> I do not want to fix the same thing twice, so I built a desktop that sets itself up in one command and
> keeps every setting one keypress away. Laziness is not the enemy of good work, it is the reason for it.

> *"Laziness: the quality that makes you go to great effort to reduce overall energy expenditure."*
> — **Larry Wall**, creator of Perl (*Programming Perl*)

This repository is my own Arch setup, kept as a single source of truth. It is deliberately opinionated:
one Tokyo Night palette, square corners, the same key names on every monitor, and **one installer**.
The README you are reading is the whole manual — there is no second README and
no hidden step you have to remember. If you change something by hand and it turns out to be useful, put
it back in the repo and run `bash install.sh` again; the installer is safe to re-run and backs up files
it replaces.

Three rules keep the laziness honest:

1. **Install once.** `bash install.sh` installs the desktop, packages, themes, wallpapers
   and config files. `SKIP_*=1` variables skip a part when you want to.
2. **Change without rebuilding.** Shortcuts, default apps, widgets, night mode, location permissions and
   audio outputs all live in `SUPER + I`. Your choices are stored in `~/.local/state/krmv-setup/`, so a
   re-run of the installer does not erase them.
3. **Keep an escape hatch.** Every old config is backed up, and `sudogui --check` / `hyprctl configerrors` tell you what is wrong instead of leaving you to guess.

## What you get

| Part | What it does |
| --- | --- |
| **Hyprland** (Lua config) | Split into small files: `conf/display.lua`, `input.lua`, `autostart.lua`, `keybinds.lua`, `env.lua` |
| **Quickshell bar** | Workspaces, clock with calendar on hover, CPU / RAM / disk details on hover, volume and brightness with sliders, Wi-Fi / Ethernet status, Wi-Fi and Bluetooth panels (connect, pair, passwords), battery (live via UPower: hover shows charge, time to full / time left, power draw and health), tray icons, power button. Only one hover popup is open at a time |
| **Notifications** | Built into the bar. Every notification stays 10 seconds and shows a countdown line (hover pauses it). Click one to jump to that app's window; chat apps (Telegram, Discord, ...) get a reply box when they support it |
| **On-screen display** | Volume and brightness changes (Fn keys, scroll, sliders) show a small level indicator at the bottom center. It shows "Muted" when muted |
| **Media** | Any player that speaks MPRIS (Spotify, VLC, mpv, YouTube / Netflix / music in Chrome or Firefox): back / play-pause / next, the title and the time between the launcher and the clock. Hover for the full info and a seek slider |
| **Volume mixer** | Hover the volume icon: master slider; click the small arrow (bottom right) for one slider and mute per app. Every app with an audio stream is listed (Steam, Telegram, Discord, browsers...). Running apps that are silent at the moment are listed too, and their slider works: the volume is remembered and applied when the app starts making sound |
| **Settings** | `SUPER + I`, or type `settings` in the launcher: Display, Appearance, Network, Devices, Sound, Notifications, Input, Widgets, Privacy, Apps, Shortcuts, System. Wi-Fi with the password typed right there, the camera switch, default apps and every keyboard shortcut are in it. A rofi version is the fallback when the bar is not running (`KRMV_OLD_SETTINGS=1 sh ~/.config/hypr/scripts/settings.sh` forces it) |
| **Default apps** | `SUPER + E` opens your default file manager (yazi by default), `SUPER + B` your default browser, `SUPER + Return` your default terminal |
| **Info boxes** | Volume and brightness, the media keys (play / pause / next / previous) and the touchpad key show a small box at the bottom center, like Windows. The media box appears only for the keys, not when you click inside a player |
| **Clock app** | Click the clock in the bar, press `SUPER + C`, or type "clock" in the launcher. Four tabs (keys **1-4**): **Calendar** (below), **Alarm** (type the time any way: `7`, `730`, `7:30`, `7:30pm`; days, a label; click an alarm to change it; snooze 5 / 10 / 15 min), **Timer** (arrows, the wheel or typing, quick buttons, or `1h30m`; a label, **+1 min**, pause), **Stopwatch** (laps with the fastest and slowest marked; Space / L / R keys). What rings shows a card under the bar with **Snooze** and **Stop**. It never takes the keyboard, so nothing you type or play is interrupted; `SUPER + C` stops it too. Everything is remembered after a restart, and what came due while the laptop slept rings when it wakes up |
| **Images** | [swayimg](https://github.com/artemsen/swayimg) is the default image viewer: tiny, native Wayland, opens nearly every format (PNG, JPEG, GIF, WebP, AVIF, HEIC, **SVG** via `librsvg`, TIFF, RAW, JXL). It gets a Tokyo Night `init.lua`. Edit-heavy work: open the file in Photoshop/GIMP from the viewer or yazi |
| **Night mode** | Open the brightness popup and click its small arrow: a night mode switch (blue light filter, `hyprsunset`) |
| **Terminal greeting** | `fastfetch` with the Tokyo Night theme greets you in zsh, bash and fish |
| **Keyboard / touchpad** | English + Russian by default. The bar chip shows the layout; **switching shows an info box**; click = next layout, **right-click = its settings** (any language). Touchpad: natural scrolling ON by default (switch it off in `SUPER + I` → Input → Touchpad: it stays off, also after rofi windows such as the launcher, the emoji picker or the font list close), speed `0.5`; USB mouse: normal scrolling. Over the volume/brightness chips two fingers up = more on a touchpad and wheel up = more on a mouse, **whatever the touchpad's natural-scrolling setting is** (the bar reads the saved setting) |
| **Editor** | Neovim with [LazyVim](https://www.lazyvim.org/) (the official starter, plugins pre-downloaded). `vim` is an alias for `nvim` |
| **Calculator** | [Arithmetic](https://github.com/armanmaurya/arithmetic) (Rust + Slint), installed by `install.sh`; the calculator key opens it floating in the middle of the screen |
| **Desktop clock** | The day in big stylized letters with the date and the time under it, same look as KDE's [Modern Clock](https://store.kde.org/p/2135653). Settings at the top of `DesktopClock.qml`. Extra net-speed and media cards can be switched on in `SUPER + SHIFT + W` |
| **Power menu** | Power icon in the bar: lock, log out, sleep, reboot, power off |
| **Lock screen** | `hyprlock`, themed. Locks automatically before sleep, so **closing the laptop lid locks the screen** (`hypridle`) |
| **kitty** | Tokyo Night terminal theme |
| **Drop-down terminal** | <code>SUPER + `</code> (the key under Esc) shows a terminal at the top of the screen you are on, the same keys hide it; what runs in it keeps running. It is your default terminal (`scripts/dropterm.sh`) |
| **SDDM** | A minimal, animated, **responsive** login screen (everything scales with the screen and rearranges on narrow or portrait ones; icons are drawn, no icon font needed): the wallpaper follows the mouse a little, big clock whose digits roll with a blinking colon, one login block whose password field is just a transparent line with dots that pop in (eye button to show it, Caps Lock warning), every user clickable at the bottom (or Left / Right arrow keys), session and keyboard layout pickers, icon-only sleep / reboot / shut down that ask twice (amber, with a shrinking line), and a fade to black on login. The wallpaper can be a picture, an animated **gif** or a **video** (mp4, webm, mkv, mov; silent, looped). Put it in `hypr/wallpapers/sddm` and run `bash install.sh` again (a video also installs `qt6-multimedia` and its ffmpeg backend). Tune `dim` and `accent` in `/usr/share/sddm/themes/krmv-tokyo/theme.conf` |
| **zsh** | oh-my-zsh + powerlevel10k + autosuggestions + syntax highlighting (emacs keys, Alt+Backspace deletes a word) |
| **Dark mode** | GTK, Qt and websites follow the dark theme automatically |
| **Aliases** | `pacman` = `sudo pacman`, `yoink` = `yay -S`, `yeet` = `yay -Rns`, `yago` = `yay -Ss`, `sweep` = deep clean (see below) |
| **yay** | Installed automatically if it is missing |
| **Private DNS** | Encrypted DNS (DNS-over-TLS), off until you turn it on: `SUPER + I` → Network, or the `dns` command |
| **NetworkManager** | The standard Arch `networkmanager` package with `wpa_supplicant` and the `NetworkManager.service` enabled. Saved Wi-Fi profiles are switched to **autoconnect = yes** by `install.sh`; `SUPER + SHIFT + N` opens the Wi-Fi menu |
| **Root GUI apps** | `sudogui` tries Wayland, then XWayland. The password dialog is a polkit agent built into the Quickshell bar (`PolkitDialog.qml`, same theme as the bar; it falls back to `hyprpolkitagent` on an old Quickshell), and Qt apps use the Tokyo Night Qt palette (`qt6ct` / `qt5ct`), GTK apps the dark theme. From rofi it uses the graphical `pkexec` dialog, from a terminal `sudo`. `sudogui --check` explains what is missing |
| **Net speed** | Live `↓ / ↑` rates with a speedometer icon, in the top bar between the clock and the CPU icon, and as a desktop widget in the style of the big clock (no card, two big rows: download and upload). Every desktop widget can be dragged to its own place in the editor (`SUPER + SHIFT + W`, or double-click a widget); it starts at the bottom right. Top bar and desktop are **two separate switches** (`SUPER + I` → Widgets, or `SUPER + SHIFT + W`) |
| **Media player widget** | A "now playing" card on the desktop with cover art and a progress bar, at the top left. It shows up only while there is a player |
| **Color picker** | `SUPER + SHIFT + P` picks any pixel with `hyprpicker` and copies the hex value to the clipboard |
| **Camera** | `SUPER + SHIFT + O` opens `snapshot` (GNOME Camera, simple and dark-theme friendly) |
| **System monitor** | `btop` with the **TTY** color theme (uses your terminal's Tokyo Night colors) and the theme background **off**, written for your user **and root**. `SUPER + SHIFT + T` opens it |
| **Screenshots** | `grim` + `slurp`. `SUPER + SHIFT + S` **freezes the screen** (the mouse pointer is never in the picture: it is hidden while the screen is captured; cutting works with `imagemagick` or, without it, with Python) (hyprpicker draws an exact copy) while you select, and the selection overlay has no fade, so the picture is never tinted blue **Edit** on the notification, or `SUPER + CTRL + S` from the start, opens the picture in [satty](https://github.com/Satty-org/Satty): arrows, boxes, text, numbers, blur. Enter copies it |
| **Screen recorder** | `SUPER + SHIFT + R`: an area or the whole screen, with the computer sound, the microphone, both or none. While it records there is a red dot with the time in the bar and a red frame around the area (it is not in the video). The same keys, or a click on the dot, stop it. Videos (mp4, 60 fps) go to `~/Videos/Recordings`, and the finished file is on the clipboard: paste it into a chat. An NVIDIA card encodes by itself, otherwise the processor does (`scripts/record.sh`, `wf-recorder`) |
| **Text from the screen** | `SUPER + SHIFT + C`: select an area and the text in it is on the clipboard, from a picture, a video or an app that does not let you select (`scripts/ocr.sh`, `tesseract`, English and Russian). For another language install `tesseract-data-...` and add its code to the list in `ocr.sh` |
| **Animated wallpapers** | Drop `.mp4 .webm .mkv .mov .gif` files into `~/.config/hypr/wallpapers/animated`; `SUPER + W` cycles stills and animated ones. `mpvpaper` plays them silently and pauses when a fullscreen window covers it. Your last wallpaper is restored at login |
| **Location** | Settings → Privacy → Location: one switch for the **whole location service** (off = no app can find out where you are; it masks the GeoClue service and asks for your password), and below it the GeoClue app permissions (`/etc/geoclue/geoclue.conf`). Pick an app to switch ALLOWED / DENIED, or add one by its desktop id. A GeoClue agent runs at login for apps not on the list |
| **rofi** | Used only for the launcher (`ALT + SPACE`), the emoji picker, the shortcut list, and the clipboard history. It uses the font, the colour scheme and the accent from Settings → Appearance. Every list in Settings (fonts, keyboard layouts) is a search box inside the Settings window instead (Quickshell, `PickerDialog.qml`): type to search, names that **start** with the letters come first. The rofi window keeps its top edge fixed and grows / shrinks with the number of results |
| **Battery icon** | The battery in the bar and in the **low-battery warning** is drawn (`BatteryIcon.qml`), not taken from the icon theme (those icons were often missing): an outline with the charge in it, **amber at 20 % or less, red at 10 % or less**, and a lightning bolt while charging. The warning notification shows it with the percentage; *Settings → System → Battery → Show me the three warnings* shows the 20 %, 10 % and 5 % notifications to check them |
| **Power mode, keep awake** | Hover the battery: Saver / Balanced / Performance (`power-profiles-daemon`), and **Keep awake**, which stops the screen from turning off, locking and sleeping until you switch it off; a cup in the bar shows that it is on. On a desktop PC both are in Settings → System. Closing the lid still sleeps. With TLP, tuned or auto-cpufreq installed the power mode is left to them |
| **Game mode** | `SUPER + SHIFT + G`: no animations, blur or shadows, normal notifications stay away, an animated wallpaper pauses and, when plugged in, the power mode goes to Performance. The same keys, or a click on the gamepad in the bar, bring everything back |
| **FPS in games** | With game mode on, games show FPS, load and temperatures in the corner ([MangoHud](https://github.com/flightlessmango/MangoHud)). It appears and disappears while the game runs. For Vulkan games and Windows games in Steam. `SUPER + I` → System → Game mode |
| **Heavy programs** | Hover the CPU or RAM icon: the five heaviest programs, with an **End** button for your own ones |
| **Fans (HP OMEN, Victus)** | A fan icon in the bar with the speed of both fans, the temperatures and the fan profile. Needs [Omen Control](https://github.com/iskrmv/omen-control), which `install.sh` installs on these laptops |
| **All workspaces** | `SUPER + Tab` or four fingers up: every workspace with its windows as live pictures. Click to go there, drag a window to another workspace, middle click closes it |
| **Send to phone** | `SUPER + SHIFT + F`: scan the code with the phone and pick files up or send files to the computer in its browser. No cable, no app, nothing leaves your Wi-Fi. In yazi: select files, `O`, **Send to phone** |
| **Hotspot** | `SUPER + I` → Network → Hotspot shares the internet of a cable or a USB phone over Wi-Fi, with a QR code to join |
| **Charge limit** | `SUPER + I` → System → Battery stops charging at 60 or 80%, on laptops whose Linux driver can do that (many ThinkPad, ASUS, Dell and LG; HP not yet) |
| **Welcome window** | At the first login: keyboard languages, Wi-Fi, colours and the main shortcuts. Again: `SUPER + I` → System |
| **Microphone and camera** | An amber icon in the bar while an app listens or watches; hover it for the name of the app |
| **Wi-Fi QR code** | Wi-Fi panel → the code icon next to your network (or Settings → Network → Share): scan it with a phone to join |
| **Updates** | The bar shows how many updates are waiting (Arch and AUR); click to install. Switch off in `SUPER + I` → System → Updates |
| **Undo an update** | Before every update the installed versions are written down (a pacman hook, also for `yay`). `SUPER + I` → System → Updates → **Undo** puts the packages back to those versions, from the download cache or the Arch Linux archive. Works on every file system and leaves your files alone. When the desktop does not start: log in on `CTRL + ALT + F3` and run `sh ~/.config/hypr/scripts/updates.sh undo`. AUR packages can go back only if their old build is still in yay's cache |
| **Backup of your settings** | `SUPER + I` → System → Backup saves everything you changed in one file (no passwords) and puts it back on a new install |
| **Android apps** | Experimental. `SUPER + I` → Apps → Android apps → Set up downloads [Android Translation Layer](https://gitlab.com/android_translation_layer/android_translation_layer) from Flathub. After that a double click on an `.apk` puts the app in the launcher and starts it, without an emulator. Simple open source apps work best; apps that need Google services or exist only for ARM phones do not run. An app sees its own data and `~/Downloads`, nothing else in your home folder |
| **Settings speed** | The Settings window asks the backend only for the page that is open (`settings-api.sh state <page>`, about 0.05-0.1 s instead of about 0.8 s, and the Widgets / Apps / Shortcuts pages do not poll at all) and redraws only when something changed. Saved Wi-Fi networks are read with one `awk` instead of several programs per network |
| **Wi-Fi icon and scan buttons** | The Wi-Fi symbol in the bar and in the network list is drawn (not a font glyph) and lights 1-4 bars with the signal strength of the connected network (updated every 20 s); it is dim when Wi-Fi is on but not connected, and with Wi-Fi switched off it is the same symbol, dimmed, with a slash through it (drawn in a readable colour, not the darkest one in the bar). The scan buttons of the Wi-Fi and Bluetooth panels turn smoothly around their real centre, finish the turn they are in when the scan ends, and show hover / press feedback |
| **Popup effect** | The bar's hover popups (volume, brightness, battery, clock, media, tray menu) open like the Wi-Fi and Bluetooth panels: they start small and grow while fading in, and shrink away when they close. Panels, Settings, the power menu and the volume box use the same effect (`Reveal.qml`). **Only one thing is open in one place:** when you move to another icon or panel, the old one makes room at once, and notifications step aside for the Wi-Fi and Bluetooth panels |
| **Smooth everywhere** | Highlights slide (workspaces, tabs, option buttons, the Settings sidebar), notifications glide in and out, submenus unfold. Closing is always faster than opening, so nothing lies on top of the next thing. **Animations → Off** switches all of it off |
| **yazi: clipboard and opening files** | What you copy (`y`) or cut (`x`) in yazi also goes to the **system clipboard** as files (plugin [XYenon/clipboard.yazi](https://github.com/XYenon/clipboard.yazi), installed by `install.sh` with `ya pkg add XYenon/clipboard`; it is AGPL-3.0, so it is not copied into this repo), and **`Ctrl + V`** pastes the files from the system clipboard into the folder you are in; yazi's own `p` still pastes what you yanked inside yazi. **Enter** opens a file with the app you chose in **Settings → Apps**. The Open menu (`O`) has the other choices, e.g. *Neovim (here)* to edit a text file right inside yazi. `EDITOR` and `VISUAL` are `nvim` |
| **Default apps** | `SUPER + I` → Apps: 23 kinds (browser, email, text, code, archives, office, PDF, e-books, images, photo editing, video, music, 3D models, fonts, disk images, Windows programs ...), each with the fitting apps first and every other installed app after them. A choice counts at once and for every file type of that kind; **Types** gives a single type its own app, and any command, script or AppImage can be typed in. The same choice is used by **yazi (Enter)**, browsers, chats and every other app (`~/.config/mimeapps.list`), and terminal programs like Neovim open in your terminal. `install.sh` only fills in what has no app yet |
| **Media widget** | The bar's media widget shows and controls **every MPRIS player**: browsers (YouTube and most video sites; a site that gives no title shows the browser's name), and **mpv** through the `mpv-mpris` plugin that `install.sh` installs. A browser only publishes a player after the video has played for a few seconds and has sound |
| **Display settings** | `SUPER + I` → **Display**: resolution, **custom resolution**, refresh rate, scale (only sizes that stay sharp, the recommended one marked ★), rotation, on / off, duplicate. With two or more screens there is a **map**: drag the screens the way they stand on your desk, the edges snap together. **Custom** next to the resolution takes width × height at Hz, or a ready suggestion; a kept one stays in the list. **Advanced** has adaptive sync (VRR), 8- or 10-bit colour and the colour mode (HDR). **Apply** checks what the screen really accepted: a refused mode is undone and named, and without **Keep** within 15 seconds everything goes back by itself, even if the bar is gone. Saved in `~/.local/state/krmv-setup/monitors.tsv`, read by `conf/display.lua` at login; `scripts/display.sh` does the work |
| **Screen mode (Fn display key)** | With a second screen connected, the **Fn display key** (`XF86Display`, on many laptops Fn + F7 or F8) and **`SUPER + P`** go through four modes like Windows + P: **laptop screen only** → **duplicate** (mirror) → **extend** → **other screen only**. The same four choices are at the top of Settings → Display. Your resolution, scale, rotation and the place of every screen are kept, and a screen is never switched off unless another one stays on. The mode is remembered for the next login, except that the laptop screen is always on at login (started without the other screen it would be black). Change the shortcut in Settings → Keyboard shortcuts (`displaymode`). `scripts/display-mode.sh cycle|set <mode>|status` does the work |
| **Colours and glass** | Settings → **Appearance**. **Colours**: seven schemes (Tokyo Night = default, Catppuccin Mocha, Nord, Gruvbox, Dracula, Rose Pine, Everforest) for the bar, panels, popups, Settings and notifications, and your own **accent colour** (the colour of every icon and highlight: ten swatches or any `#rrggbb`). **Glass**: the windows are a little see-through (**Transparency** on / off, how much: Subtle 92 % / Light 85 % / Medium 75 %) and **Blur** blurs what is behind them; the two switches are independent (blur only shows when transparency is on). Everything changes at once. Blur is a Hyprland layer rule (`krmv-quickshell-blur` in `conf/rules.lua`, for the `quickshell` namespace, with `blur_popups`), switched with `hyprctl eval`; if that cannot reach the rule, the config is reloaded instead. The choices are in `appearance.conf` (`palette`, `accent`, `transparency`, `glass`, `blur`); *Back to the default colours and glass* resets only these |
| **Fonts and cursor** | Settings → **Appearance**. **Desktop font** (bar, panels, Settings, launcher, lock screen) and **Terminal font** (kitty): *Change* opens a search list inside Settings with the installed fonts, every name drawn in its own font (the terminal list only has fixed-width fonts). The desktop font changes at once; running kitty windows reload. **Mouse cursor**: every installed cursor theme is a button, plus a size (24 / 32 / 48 / 64): it is applied to Hyprland at once and to GTK, X11 apps and the next login; apps that are already open may keep the old cursor until restarted. `install.sh` adds FiraCode, Hack and SourceCodePro Nerd Fonts and the Bibata cursors (AUR) to choose from. The choice is saved in `~/.local/state/krmv-setup/appearance.conf` and put back after every `install.sh`. Not covered: fonts of GTK / Qt apps and the login screen **Mouse cursor**: Glass, Ink and Black are drawn for this desktop (based on [Glide](https://github.com/fr4gout/glide) by fr4gout, MIT) |
| **Plug sounds** | A short sound when the **charger** is plugged in / pulled out and when a **USB device** is plugged in / unplugged (things built into the computer, like Bluetooth or the camera, stay quiet). Settings → Sound → **Plug sounds**: switch each kind on or off, pick a style (Classic, Device, Soft or **Custom** = your own `plug.ogg` and `unplug.ogg` in `~/.local/state/krmv-setup/sounds/`), volume, and a **Hear it** button. The charger row only exists on a laptop |
| **Net-merge** | [net-merge](https://github.com/net-merge/net-merge) uses Wi-Fi and a phone (USB tethering) or an Ethernet cable **at the same time**. `install.sh` installs it and **updates an older version** (before 0.4.4 it leaked memory for hours, which can freeze a laptop, and it lost an adapter that came back, so it "stopped working"). Settings → Network → **Net-merge**: switch it on/off, **Start it when I log in**, and **Update** (shows when a new version is out; one password dialog). `scripts/netmerge.sh` runs it: if it crashes it is started again (at most 5 times in 10 minutes) and its leftover routes are cleaned up, and it can never use more than 1.5 GB of memory. Log: `~/.local/state/krmv-setup/net-merge.log` |
| **Downloads** | `install.sh` installs `ffmpeg`, `yt-dlp` and [Mister Download Manager](https://misterdownloadmanager.com) (AUR: `mister-download-manager-bin`) |
| **Laptop or desktop** | The battery indicator in the bar, the low-battery warnings and the charger sound appear **only when the computer has a battery**. A desktop PC never sees them. Nothing to configure: it is detected at install time and again while the bar runs |
| **Audio** | Settings → Audio: **"Laptop speakers too quiet?"** raises every hidden ALSA level (Master, Speaker, PCM...) to 100% and saves it; select an output; copy diagnostics |
| **Calendar and reminders** | Hover the clock: the month (the wheel changes it, a click on a day opens it). In the clock app pick a day, type and press Enter: the time is filled in already, or write it in the text (`dentist 14:30`). Click a reminder to change it, tick it off or delete it; days with reminders are marked. When one is due, a card waits until you press **Done** or **Snooze**. Arrow keys move the day, Page Up / Down the month, a click on the month's name shows the whole year. Stored in `~/.local/state/krmv-setup/reminders.json` |
| **rofi launcher** | `ALT + SPACE`: **`Tab` shrinks the launcher to just the search box (like Spotlight): nothing is listed, type a command and press Enter and it opens** (terminal programs like `btop`, `tork`, `nvim` in your terminal, GUI programs directly); `Tab` again goes back to the apps; type letters and apps that **start** with them come first, looser guesses below (`len` → Lens... first, Blender after). Type **`run <command>`** (`run btop`, `run tork`) in either mode to open it in your terminal and keep the window until you press Enter. Mistyped name → a clear red error box. Scrolling is right for touchpad **and** mouse (a small `rofi` wrapper handles it) |

| **yazi** | Preview pane and image previews are on by default (hidden files are off; press `.` in yazi to toggle them); Enter opens a file with the app from Settings → Apps, `O` shows the other ways to open it (Neovim, unpack ...) |

## The lazy guide (read this next time)

**New machine:** `git clone https://github.com/iskrmv/krmv-setup.git && cd krmv-setup && bash install.sh`, reboot, choose Hyprland. Done.

**"I forgot how to do X" cheat sheet**

| I want to... | Do this |
| --- | --- |
| Open an app | `ALT + SPACE`, type its first letters, Enter |
| Run a command-line tool | `ALT + SPACE`, press `Tab` (a command box with no list), type `btop`, Enter (or type `run btop` to keep the terminal open at the end) |
| Switch between open windows | Hold `ALT`, tap `TAB` for the next one (`SHIFT + TAB` goes back), let go of `ALT` to switch. A quick tap = previous window |
| Go back to the classic password dialog | `SUPER + I` → Password dialog (themed / classic) |
| Change resolution, refresh rate, scale, rotation, where the screens are | `SUPER + I` → Display: change it, **Apply**, then **Keep** (15 seconds, otherwise it goes back) |
| Play 4:3 stretched on a 16:9 screen (CS2 and others) | Steam → game → Properties → Launch options: `krmv-stretch %command%` (once). Then `SUPER + I` → Display → Stretched resolution: switch it ON/OFF and pick the method. **Native Wayland** (default) is the same as `SDL_VIDEO_DRIVER=wayland %command%`: pick the 4:3 resolution inside the game, full speed, normal mouse, no Steam overlay (the overlay needs X11). **gamescope** keeps the Steam overlay; its frame rate is set from your monitor now, and `KRMV_GAMESCOPE_ARGS=--force-grab-cursor` helps if the mouse does not capture |
| Stretch only ONE game / give one game its own size | Put the launch option on that game only. Own size: `KRMV_STRETCH=1280x960 krmv-stretch %command%`; never stretch it: `KRMV_STRETCH=off krmv-stretch %command%` |
| Mouse or touchpad speed, acceleration, scrolling, tap to click | `SUPER + I` → Input (everything is saved and comes back at login; "Mouse for games" = flat profile) |
| Use a resolution that is not in the list | `SUPER + I` → Display → **Custom** next to the resolution → **Use** → **Apply** |
| Turn on FreeSync / G-Sync (VRR) or 10-bit colour | `SUPER + I` → Display → Advanced |
| Low battery warnings | Laptops only. At 20%, 10% and 5%, each once. The last two stay until you close them; plugging in the charger takes them away. Switch off in `SUPER + I` → System → Battery |
| Change how animated the desktop is | `SUPER + I` → Appearance → Animations. **Preset:** Off, Snappy, **Sharp** (default), Classic (Hyprland's own), Calm, Smooth, Fluid, Spring, Playful. **Speed:** Slow, Normal, Fast. **Windows:** Auto, Pop, Zoom, Slide, Rise, Drop, Gnome, Fade. **Workspaces:** Auto, Slide, Vertical, Fade, Slide + fade, Vertical + fade. **Popups and panels:** Grow, Zoom, Slide, Fade, None. **Terminal** (kitty): a soft cursor blink, a short trail when the cursor jumps, gliding touchpad scrolling. It applies at once. Edit the curves in `conf/animations.lua` |
| Resize a tiled or floating window | `SUPER + CTRL + arrows` (hold to keep resizing); or `SUPER` + right mouse drag |
| Open my phone's files in yazi | Plug it in, unlock it, choose **File transfer**: it is mounted in **`/home/Phone`** by itself (`yazi /home/Phone`). `SUPER + I` → **Devices** → Phone: the switch, the folder (**/home/Phone** default, or `~/Phone`; changing it works at once), **Mount now**, **Unmount** and **copy diagnostics**. adb and scrcpy keep working: the automatic mount waits for adb, does not start while `scrcpy` runs (use **Mount now**), tries three times and reconnects adb if it lost the phone. yazi only lists the phone's folders (no previews: the phone answers one request at a time); renaming a FILE on the phone is slow with `jmtpfs` (it copies it). From a terminal: `sh ~/.config/hypr/scripts/phone-mount.sh mount` (or `umount`, `diagnose`, `restart`). Log: `~/.local/state/krmv-setup/phone-mount.log` |
| Turn the screen off / sleep after a while | `SUPER + I` → System → **Screen off and sleep**: screen off, lock and sleep after 1 min ... 1 h, each on its own. Default: **never** for all three. A playing video or game keeps the screen on. No hibernation. (`scripts/power.sh` writes `hypridle.conf`) |
| Airplane mode | `SUPER + I` → Network → **Airplane mode**: Wi-Fi, mobile data and Bluetooth off at once; off again turns back on only what was on |
| Use a VPN | `SUPER + I` → Network → **VPN** → **Add a VPN from a file** (a `.ovpn` OpenVPN or `.conf` WireGuard file from your provider, in Downloads / Documents / home), then switch it on. Remove it there too |
| Bluetooth devices | `SUPER + I` → **Devices** → Bluetooth: on/off, this computer's name, visible to others, **Find new devices** and click one to pair; click your devices to connect / disconnect (battery % when the device tells it); "⋯": rename, connect by itself, block, forget |
| Sound like a pro | `SUPER + I` → **Sound**: every output and microphone with its own volume and mute (click one to use it; playing apps move along), "⋯" for the socket (speakers / headphones) and left-right balance, **each playing app**: volume, mute and which output it plays on, **sound card modes** (HDMI, a headset's good sound vs. microphone), and up to 150% if you allow it |
| Notifications | `SUPER + I` → **Notifications**: do not disturb (urgent ones still show), how long a popup stays (5-30 s or until closed), the corner, a sound, and a switch per app to hide its notifications |
| Clipboard history | `SUPER + V` shows it. `SUPER + I` → Privacy → **Clipboard history**: switch remembering off, or **clear** it |
| Use a USB stick or USB disk | `SUPER + I` → **Devices** → USB drives: plugged-in drives are listed; **Mount** puts one in **`/home/Usb/<its name>`** (or see them in `~/Usb`, a shortcut to the same place), **Open** shows it in yazi, **Unmount** before you pull it out. **Mount USB drives automatically** is **off** by default. Done with `mount` / `umount` by `/usr/local/bin/krmv-usb`, which only accepts a USB drive and a folder in `/home/Usb` and runs without a password (a sudo rule for exactly that program). FAT / exFAT / NTFS drives show your files as yours. From a terminal: `sh ~/.config/hypr/scripts/usb-mount.sh mount all` (or `umount all`) |
| Change what the desktop clock shows | `SUPER + I` → Widgets → Clock widget: day, date, 24-hour or AM/PM, dashes, size |
| Change the font or the mouse cursor | `SUPER + I` → Appearance |
| Change or turn off DNS | `SUPER + I` → Network → Private DNS |
| Change or turn off the plug sounds | `SUPER + I` → Sound → Plug sounds |
| Connect to Wi-Fi, switch to another network | Click the Wi-Fi icon in the bar, or `SUPER + I` → Network → Wi-Fi: **one list**, the network you are on first. Click another network to switch (no "disconnect" first); a password opens a box right under the network and a wrong password says so. "⋯" on a saved network: connect by itself, change password, forget. Every step has a time limit (25 s), so Settings and the bar never hang on a slow network, and clicking a second network while the first is still connecting simply switches to the second |
| Use Wi-Fi and a phone together | Plug the phone in, switch on USB tethering, then `SUPER + I` → Network → Net-merge |
| Download torrents in the terminal | `ALT + SPACE`, `run tork` |
| See every shortcut | `SUPER + /` |
| Change a shortcut or a default app | `SUPER + I` |
| Add a keyboard layout | `SUPER + I` → Input, or right-click the `EN` chip in the bar |
| Pick a color from the screen | `SUPER + SHIFT + P` |
| Screenshot an area (screen freezes) | `SUPER + SHIFT + S` |
| Use an animated wallpaper | Copy a video/GIF into `~/.config/hypr/wallpapers/animated`, press `SUPER + W` until it shows |
| Telegram / Discord notification sounds ignore my app volume | `scripts/appvol-daemon.sh` (started at login) applies your remembered per-app volume the moment an app opens a NEW sound stream, so short sounds obey it too |
| App volume does nothing | Per-app sliders (bar volume popup and the media widget) set the volume through three paths, the last one is `scripts/appvol.sh` (PulseAudio sink inputs). Check by hand: `pactl list sink-inputs short`, then `sh ~/.config/hypr/scripts/appvol.sh firefox 40` |
| Media controls (bar popup and desktop widget) | Only what the player supports is shown: shuffle and repeat (Spotify, VLC), back / forward 10 s (YouTube, videos, podcasts), play / pause / next / previous, the player's own volume, and a button that brings its window to the front. A YouTube tab simply has no shuffle or repeat |
| Night mode | `SUPER + I` → Display → Night mode |
| Show or hide a desktop widget | `SUPER + I` → Widgets |
| Move the clock, net speed or media widget | `SUPER + SHIFT + W`, drag each one, `Enter` saves, `R` resets all |
| Switch location off for every app | `SUPER + I` → Privacy → Location → **Location services** |
| Allow or block one app's location | `SUPER + I` → Privacy → Location |
| Quiet laptop speakers | `SUPER + I` → Audio → "Laptop speakers too quiet?" |
| Add a reminder | Click the clock, pick the day, type, Enter |
| Free disk space | `sweep` (or `sweep --all`) |
| Check a desktop widget | `SUPER + I` → Desktop widgets shows `[ON]`/`[OFF]`; `qs -p ~/.config/hypr/theme/quickshell/shell.qml ipc call widgets status`; errors: `qs log -p ~/.config/hypr/theme/quickshell/shell.qml` |
| Find out why something is broken | `hyprctl configerrors`, `sudogui --check`, run `qs -p ~/.config/hypr/theme/quickshell/shell.qml` in a terminal |

**Where things live**

| What | Where |
| --- | --- |
| Hyprland config pieces | `~/.config/hypr/conf/*.lua` |
| Bar, widgets, notifications | `~/.config/hypr/theme/quickshell/*.qml` |
| Helper scripts | `~/.config/hypr/scripts/` |
| Your choices (alarms, reminders, layouts, widgets, wallpaper) | `~/.local/state/krmv-setup/` (never overwritten by the installer) |
| Old configs the installer replaced | `backup-<time>` folders and `*.bak-<time>` files |

**Golden habit:** when you fix something by hand, copy the fixed file back into this repo, commit, and the next install already has it.

**Things that depend on your hardware (check once)**

- Rofi scroll direction: if it feels reversed, delete the two `ml-row-*` lines in `theme/rofi/config.rasi`.
- Chrome / Electron scroll speed: the installer sets native Wayland flags; restart the browser once.
- Location needs working Wi-Fi geolocation (GeoClue); desktop PCs without Wi-Fi get no position.
- Blue-tinted screenshots: if they still happen, turn night mode off once and tell me.

## Shortcuts

Press **SUPER + /** at any time to see this list on screen.

| Keys | Action |
| --- | --- |
| `SUPER + /` | Show all shortcuts |
| `ALT + SPACE` | App launcher; type a command if the app is not listed |
| `SUPER + Return` | Terminal (kitty). The HP Omen key does the same |
| `SUPER + E` | Default file manager (yazi) |
| `SUPER + V` | Clipboard history |
| `SUPER + .` | Emoji picker: type letters and emoji whose **name starts with them come first** (`fir` → fire, fireworks, fire engine), then looser guesses (a later word, or a keyword: `laugh`, `lol`); the choice is copied to the clipboard |
| `SUPER + SHIFT + P` | Color picker (copy a hex value) |
| `SUPER + SHIFT + O` | Camera |
| `SUPER + SHIFT + T` | System monitor (btop, in the default terminal) |
| `ALT + TAB` | Hold ALT, tap TAB to walk the window list, release ALT to switch |
| `SUPER + SHIFT + A` | Choose an audio output |
| `SUPER + SHIFT + N` | Wi-Fi / NetworkManager menu (autoconnect, connect, list) |
| `SUPER + SHIFT + S` | Screenshot: select an area |
| `Print` | Screenshot: the focused monitor, instantly |
| `CTRL + Print` | Screenshot: all monitors, instantly |
| `CTRL + SHIFT + Print` | Screenshot: the focused window, instantly |
| `SUPER + CTRL + S` | Screenshot of an area, then draw on it |
| `SUPER + SHIFT + C` | Copy the text in a selected area |
| `SUPER + SHIFT + R` | Screen recorder; again: stop |
| `SUPER + Tab` | All workspaces with their windows |
| `SUPER + SHIFT + F` | Send files to a phone, or get files from it |
| `SUPER + SHIFT + G` | Game mode on / off |
| `SUPER + scroll` | Screen magnifier; `SUPER + middle click`: back to normal |
| <code>SUPER + `</code> | Drop-down terminal |
| `SUPER + I` | Settings (default apps, shortcuts, widgets, location, audio, night mode) |
| `SUPER + C` | Clock app: calendar, alarm, timer, stopwatch (also: click the clock); stops an alarm that rings |
| `SUPER + B` | Default web browser |
| `SUPER + W` | Next wallpaper |
| `SUPER + SHIFT + W` | Desktop widget editor: move the clock, toggle net speed and media output, Enter saves, R resets, Esc cancels. Double-clicking the clock does the same |
| Calculator key | Calculator ([Arithmetic](https://github.com/armanmaurya/arithmetic)) |
| `SUPER + Q` | Close window |
| `SUPER + K` | Force kill the whole application (also Steam and Waydroid: apps can no longer hijack your shortcuts) |
| `SUPER + F` | Fullscreen |
| `SUPER + T` | Toggle floating |
| `SUPER + Arrow keys` | Move focus |
| `SUPER + SHIFT + Arrow keys` | Move the window |
| `SUPER + 1 ... 0` | Go to workspace 1-10 |
| `SUPER + SHIFT + 1 ... 0` | Move window to workspace 1-10 |
| `SUPER + left / right mouse drag` | Move / resize window |
| `SUPER + R` | Reload the Hyprland config |
| `SUPER + L` | Lock screen |
| `SUPER + SHIFT + E` | Log out |
| 4-finger swipe left / right (touchpad) | Switch workspace |
| 4-finger swipe up (touchpad) | All workspaces |
| Volume / brightness keys | Change volume and brightness (the bar updates instantly) |
| Media keys (Fn + play / pause / next / previous) | Control the player you used last |
| `ALT + SHIFT` | Switch keyboard layout (or click / right-click the layout chip in the bar) |

Power menu keys: `L` lock, `E` log out, `S` sleep, `R` reboot, `P` power off, `Esc` cancel.

## Install options

Environment variables for `install.sh`:

| Variable | Effect |
| --- | --- |
| `YES=1` | No questions from pacman (`--noconfirm`) |
| `SKIP_PACKAGES=1` | Do not install packages or yay |
| `SKIP_SDDM=1` | Do not touch SDDM |
| `SKIP_ZSH=1` | Do not touch zsh |
| `SKIP_NVIM=1` | Do not install LazyVim |
| `SKIP_DNS=1` | Do not install the `dns` command |

Example: `YES=1 bash install.sh`. The script is safe to run again. Your old files are never lost: they are saved as
`~/.config/hypr/backup-<date>/` and `<file>.bak-<date>`.

## Repository layout

```
install.sh              the installer
hypr/                   -> ~/.config/hypr
  hyprland.lua            main file, only require() calls
  hypridle.conf           lock before sleep / lid close
  conf/                   display, input, env, autostart, keybinds
  theme/
    quickshell/           the bar, notifications and power menu (QML)
    rofi/ kitty/ yazi/    linked to ~/.config/rofi, ~/.config/kitty and ~/.config/yazi
    btop/                 Tokyo Night btop theme (user + root)
    hyprlock/             lock screen theme
    gtk/ qt6ct/ portal/   dark mode settings
    theme.lua             gaps and borders
  scripts/                wallpaper, brightness, screenshot, clipboard, emoji, keys, focus-app, dark-mode,
                          color, layout, audio, network, launcher, run-in-terminal, sudogui, settings, sweep,
                          phone-mount, plug-sound, battery, appearance
  shell/                  aliases for bash / zsh / fish
  data/                   emoji list and the shortcut list
  wallpapers/desktop      still desktop wallpapers
  wallpapers/animated     videos and GIFs played by mpvpaper
  wallpapers/sddm         login screen wallpaper
docs/concept.gif          the animation at the top of this README (concept.png is the still image)
dns/dns                   the DNS-over-TLS switcher installed by install.sh
sddm/krmv-tokyo/        SDDM theme
zsh/zshrc               -> ~/.zshrc
```

## Customizing

- **Wallpapers:** put still images in `~/.config/hypr/wallpapers/desktop` and videos/GIFs in
  `~/.config/hypr/wallpapers/animated` (random one at login, `SUPER + W` for the next). `mpvpaper` handles the
  animated files, `swaybg` the stills. For the login screen put a picture, gif or video in `wallpapers/sddm` and run `bash install.sh` again.
- **Desktop clock:** the look and settings are in `hypr/theme/quickshell/ClockFace.qml` (`showDay`, `showDate`, `showTime`, `use24Hour`, `timeDecor`, `textColor`, `sizeScale`). To move it press `SUPER + SHIFT + W` (or double-click it), drag it, press Enter: the place is remembered in `~/.local/state/krmv-setup/clock-position`. The day name uses the Anurati font, which `install.sh` downloads from the original KDE widget's repository (it is free for personal use, so it is not stored in this repo); the rest uses Poppins.
- **Media in browsers:** works out of the box (Chrome, Firefox). For mpv install `mpv-mpris`.
- **Colors / font:** the `theme` block at the top of `hypr/theme/quickshell/shell.qml` (one `icon` color for every icon).
  The Quickshell bar reloads by itself when you save a file.
- **Hide a tray icon:** add a word to `trayHide` in `shell.qml`. Run `qs` in a terminal to see each tray item's id.
- **Scroll direction, trackpad speed:** `hypr/conf/input.lua` (touchpad natural scrolling ON, speed `0.5`;
  mouse normal). The brightness and volume chips intentionally use the opposite direction so two fingers up
  always increase the value. rofi is an X11 app, so its mouse-wheel rows are swapped in `hypr/theme/rofi/config.rasi`
  to match native Wayland apps. Chrome/Chromium get `--ozone-platform=wayland` flag files in `~/.config`
  so their scroll speed matches native Wayland apps.
- **Network:** the installer uses Arch's standard `networkmanager` package (`nmcli` + `wpa_supplicant`) and enables
  `NetworkManager.service`. Saved Wi-Fi profiles get `connection.autoconnect=yes` automatically; you can redo this
  any time with `SUPER + SHIFT + N` or `sh ~/.config/hypr/scripts/network.sh autoconnect`. If you had no saved Wi-Fi
  yet, connect once through the menu and autoconnect is set for that network too.
- **File manager:** `hypr/theme/yazi/yazi.toml` keeps hidden files, the preview pane and image previews on.
- **System monitor theme:** `hypr/theme/btop/krmv.theme` is installed for your user and for root. In a real TTY
  btop always uses its built-in 16-color theme (upstream has no separate TTY theme key).
- **Shortcuts:** `hypr/conf/keybinds.lua`. Keep `hypr/data/shortcuts.txt` in sync, it feeds `SUPER + /`.
- **Idle lock (lock after N minutes):** uncomment the `listener` block in `hypr/hypridle.conf`.
- **HP Omen key:** bound to `XF86Launch2` (the kernel's name for it). If it does nothing on your model, run `sh ~/.config/hypr/scripts/find-key.sh`, press the key and put the printed name in `keybinds.lua`.
- **Touchpad gestures:** `hypr/conf/gestures.lua` (4-finger swipe switches workspaces).
- **Keys in zsh:** emacs style by default (Alt+Backspace deletes a word, Ctrl/Alt + arrows move by word). Want vi mode? Change `bindkey -e` to `bindkey -v` in `zsh/zshrc`.

## Changing shortcuts and default apps

Press `SUPER + I`:
- **Network**: enable autoconnect for every saved Wi-Fi profile, connect to a network, or list saved connections.
- **Default apps**: pick the app for each job (fitting apps first, then all others). **Types** sets the app of a single
  file type, **By file type** finds any type by its ending.
- **Desktop widgets**: move widgets, toggle the net speed chip and the media output card.
- **Location**: see which portal/Flatpak apps are allowed or denied and switch them; native apps keep their own settings.
- **Audio**: select the output, reset the laptop speaker port to 100%, or save/copy full PipeWire diagnostics.
- **Keyboard shortcuts**: pick a shortcut and type the new keys, for example `SUPER + SHIFT + T`. It rejects invalid
  combinations and keys that are already used. Your changes are saved in `~/.local/state/krmv-setup/binds.user.tsv`
  and survive `install.sh`; "Reset all shortcuts" removes them.
- The defaults live in `hypr/data/binds.tsv`; `scripts/gen-binds.sh` turns them (plus your changes) into
  `conf/custom-binds.lua` and into the `SUPER + /` list. A few fixed shortcuts (windows, workspaces, arrows) stay in `conf/keybinds.lua`.

## Desktop widgets

Out of the box the desktop looks like the picture at the top: the player at the top left, the clock on the right, the
net speed at the bottom right. The places scale with the screen.

`SUPER + SHIFT + W` (or a double-click on a widget) opens the editor: drag, `Enter` saves, `R` puts everything back,
`Esc` cancels. The switches are also in `SUPER + I` → Widgets. The choices are kept in
`~/.local/state/krmv-setup/widgets.json`, the clock's place in `clock-position`.

## Private DNS (`dns`)

Encrypted DNS (DNS-over-TLS) for the whole system. It stays off until you turn it on, in `SUPER + I` → Network or here:

| Command | What it does |
| --- | --- |
| `dns dns.adguard.com` | Use this server (a name or an IP address) |
| `dns status` · `dns test` | Show the state · check that it works |
| `dns stop` | Go back to the settings from before |

Some public networks block it or need a login page first: run `dns stop` there. `SKIP_DNS=1` leaves the command out of
the install.

## Cleaning up: `sweep`

One command for a deep clean of Arch:

```bash
sweep          # pacman + yay caches (keeps the newest version of installed packages), orphans (asks), old logs, thumbnails, pip/npm caches
sweep --all    # also deletes EVERY cached package file and offers to empty the trash
sweep -y       # no questions
```

It always removes the cached files of packages you uninstalled, and prints how much space it freed. Stale entries in
`/var/cache/pacman/pkg/` that are directories (not files) are removed too, without an error.

## Your powerlevel10k settings

Run `p10k configure` once. To make the prompt identical on every machine, copy the result into the repo:

```bash
cp ~/.p10k.zsh zsh/p10k.zsh
```

`install.sh` installs it automatically (only when `~/.p10k.zsh` does not exist yet).

## Laptop lid

Closing the lid suspends the laptop (systemd-logind default). `hypridle` locks the screen right before it sleeps, so
the lock screen is waiting when you open the lid. With an external monitor connected, logind may ignore the lid
(`HandleLidSwitchDocked`), then nothing sleeps and nothing locks. Use `SUPER + L` there.

## Troubleshooting

- **The phone does not mount:** unlock it and choose **File transfer (MTP)** (charge-only mode shows nothing). The watcher waits about 40 seconds for that. If it still fails, press `SUPER + I` → Devices → Phone → **copy diagnostics** (or run `sh ~/.config/hypr/scripts/phone-mount.sh diagnose`) and send the result. Old versions could stop mounting without a word after a folder change or an unplug (the background watcher could not restart); if you updated from such a version, run `sh ~/.config/hypr/scripts/phone-mount.sh restart` once or log in again.
- **The laptop froze while switching Wi-Fi networks:** update net-merge (Settings → Network → Net-merge → **Update**; versions before 0.4.4 leaked memory). If it happens again, after the restart press Settings → Network → Wi-Fi → **Save a report** and send `~/.local/state/krmv-setup/wifi-diagnose.txt`: it holds your Wi-Fi card and driver and the last kernel messages before the freeze.
- **No plug sound:** the sounds come from `sound-theme-freedesktop` and are played with `paplay`. Check `SUPER + I` → Sound → Plug sounds → **Hear it**, and that the sounds are not switched off there.
- **GUI apps that need root (Ventoy GUI, PINCE, GParted) do not open:** root is not allowed to draw on your desktop by default.
  `install.sh` installs XWayland, `xhost` and the Qt X11 helper libraries, and allows root at login.
  Start such apps with `sudogui` (`sudogui ventoygui`, `sudogui PINCE`): it tries Wayland first, then X11,
  prints the app's own error, uses the same Tokyo Night colors for its status messages, and asks GTK/Qt for the dark theme.
  From a launcher it automatically opens the graphical `pkexec` password dialog; from a terminal it uses `sudo`.
  `sudogui --x11 ...` / `--wayland ...` force one way. `sudogui --check` lists what is missing.
  From the command launcher: Ventoy and PINCE ask for the password through the polkit dialog (the polkit agent is started at
  login). Log out and in once after `install.sh`.
  pkexec only accepts administrators from the `wheel` group: if the polkit password dialog says "Not authorized", add yourself:
  `sudo usermod -aG wheel $USER` and log in again.
- **Wi-Fi does not connect by itself:** the installer uses standard `NetworkManager` and enables autoconnect only for
  **saved** profiles. Open `SUPER + SHIFT + N → Enable autoconnect for saved Wi-Fi`, or connect to the network once so
  a profile is created. Check with `nmcli -t -f NAME,TYPE,AUTOCONNECT connection show`.
- **DNS lookups fail after `dns ...`:** only port 853 is used (no plaintext fallback), so a captive portal or a network that blocks DoT will break lookups. Run `dns stop` to return to DHCP DNS, then check `dns status` / `dns test`.
- **Laptop speakers sound quieter or slower than headphones:** open `SUPER + I > Audio > Reset laptop speakers`, then use
  `Select an output` to make sure the speaker port (not the headphone port) is active. If it still sounds wrong, run
  `Collect audio diagnostics` and send the saved `~/.local/state/krmv-setup/audio-diagnostics.txt`; the cause is hardware/
  PipeWire routing specific and the file shows the exact ports and profile in use.
- **`SUPER + K` does not stop Waydroid:** Android can grab the compositor's keys. Try `SUPER + SHIFT + K` (same helper,
  but it stops the whole Waydroid session). If the shortcut still never reaches Hyprland, open the command launcher from
  another window and run a terminal command like `waydroid session stop`.
- **A clicked link does not bring up the browser:** `hypr/conf/misc.lua` turns on `focus_on_activate`, so a window that asks
  for attention is focused (and its workspace is shown). It only works if the app that opens the link hands over the
  focus request, which most do (Telegram, Discord, Chrome, Firefox).
- **Another keyboard layout (e.g. Uzbek):** change `layouts` at the top of `hypr/conf/input.lua` and the `localectl` line in `install.sh`.

- **The bar does not appear / something is broken:** run it in a terminal to see the errors:
  `pkill qs; qs -p ~/.config/hypr/theme/quickshell/shell.qml`
- **A window sticks out of its border (often when two apps share a workspace):** some apps have a minimum size that is bigger
  than the tile they get, and Hyprland lets them overflow. Float that window with `SUPER + T`. To investigate, run `winfo`
  while it happens and send the output (it lists window sizes, XWayland or Wayland, and the monitor scale).
- **A window opens covering the whole screen:** that is a maximize request from the app; `hypr/conf/rules.lua` ignores them. Check with `hyprctl clients | grep -B8 fullscreen`. A single window in a tiling layout always fills the workspace (inside the gaps); `SUPER + T` makes it floating.
- **Hyprland config errors:** `hyprctl configerrors`
- **A notification does not show:** make sure no other daemon runs: `pgrep -a "mako|dunst|swaync"`
- **Emoji look like empty boxes:** `fc-list | grep -i "noto color emoji"`, install `noto-fonts-emoji`
- **SDDM theme preview:** `sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/krmv-tokyo`

## License

The code in this repository is released under the [MIT License](LICENSE): use it, change it, share it.
Not covered by it:
- the wallpapers in `hypr/wallpapers/` belong to their authors;
- the Anurati font is not stored here: `install.sh` downloads it from the original KDE Modern Clock repository;
- the desktop clock only imitates the look of KDE's [Modern Clock](https://store.kde.org/p/2135653) (GPL-3.0), no code was copied.

## Notes

- Built for Arch Linux. Needs Hyprland with the Lua config (0.55 or newer) and Quickshell.
- Quickshell is installed from the official repository when it is there, otherwise from the AUR (`quickshell-git`).

## A note on AI

Honesty first: the bug fixes in this repository were made with the help of AI tools (Claude and opencode), and
every change was then reviewed and tested by hand on my own laptop. The ideas, the design, the look and the
decisions are mine; the AI helped to find and fix bugs faster. If you use this setup and read the code, you will
find it plain shell, Lua and QML, with comments that explain *why* things are done: judge it by what it does.
