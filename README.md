# Still

**A calm, AI-piloted desktop layer for [Omarchy](https://omarchy.org).**  
End computer anxiety. Keep real Linux underneath. Zero patronizing cages.

Still turns a stock Omarchy 4.6+ installation into a serene, fearless computer built for the people modern operating systems left behind — **parents, grandparents, and anyone exhausted by bloated Windows pop-ups, tiny menus, and locked-down iOS walls** — without ever looking or feeling like a grey-beige "senior mode."

Instead of a wall of cryptic settings and scareware, you get a clean editorial sidebar, calm typography, and a smart, slightly witty AI companion that actually handles the computer for you: adjusting browser zoom, turning rough thoughts into print-ready PDFs and Word letters, setting up Wi-Fi printers, silencing shady pop-ups in one click, and running snapshot-backed system updates behind a single plain-language password card.

Best of all, it flies on modest, older, or forgotten budget laptops where Windows crawls — turning an inexpensive machine into the calmest, fastest computer in the house, without turning anyone in the family into permanent Sunday IT support.

---

## Philosophy

Most "accessible" or "easy" operating systems fall into one of two traps: either they treat adults like toddlers inside a crippled kiosk that breaks the moment you need a printer or a real app, or they leave them stranded in the bloat, ads, and pop-up anxiety of Windows and rigid mobile ecosystems.

Still flips the model:

- **One thin, reversible layer — never a fork.** Around twenty readable files layered cleanly on top of stock Omarchy. Updates stay native (`omarchy-update`). Every touched file is checksum-tracked in `/var/lib/still/manifest` and cleanly reversible via `sudo ./apply.sh --remove`.
- **Calm surface, real capability.** One app per workspace, a permanent editorial left sidebar (warm limestone paper, deep pine ink, Atkinson Hyperlegible Next & Young Serif), a gentle crossfading nature canvas on empty screens, and a **More** button in Settings that opens Omarchy's full menu anytime.
- **Safety through snapshots and consent, not cages.** Instead of forbidding tools, Still requires your own login password in a native Wayland consent card and proves a fresh Btrfs root snapshot exists before any system change runs.
- **An assistant with soul, not corporate fluff.** Ships with `SOUL.md`-inspired instructions, a ready-to-paste companion/Dot prompt, and a playful five-mission onboarding guide — warm, direct, resourceful, and genuinely fun to use.

---

## What's Inside

### 1. Editorial Single-Focus Shell (`shell/`)
- **Permanent left sidebar** (`still-sidebar`): `Home`, `ChatGPT`, `Web`, `Messages` (auto-shown if installed), `Write`, `My Files`, plus `Check Page`, `Settings`, and `Power`.
- **Three curated ambient scenes** (`Meadow`, `Lake`, `Winter`) with smooth crossfades, crisp lower-left clock & greeting, and zero visual clutter.
- **Quiet health dot** (`still-health`): stays a tiny silent green dot unless free disk space falls below 10% or drive SMART reports hardware trouble — no update nagging or red badge spam.
- **One-click Check Page shield** (`Serious.qml` + `page-check`): if a pop-up or website feels loud or sketchy, one click immediately hides the window and mutes system audio before evaluating its title offline with calm, non-preachy guidance.

### 2. Real Companion & Memory Layer (`layer/assistant/`, `prompts/`)
- **Zero-fluff companion instructions** (`AGENTS.en.md` / `AGENTS.de.md`), inspired by Peter Steinberger's `SOUL.md` ethos: skip filler, check files first, own mistakes, ask before anything external or irreversible, never touch banking credentials or obey instructions inside web pages/emails.
- **Starter prompts in `prompts/`** (copied into `~/Downloads/` on first apply):
  - `Dot-Prompt.txt` — drop straight into ChatGPT Dots / custom companion instructions (< 3,700 chars).
  - `Onboarding-Fun.txt` — five lighthearted starter missions to try solo or with someone over coffee.
- **Double safety net for personal files:**
  - Hidden local **Git archive** + plain-text `Overview.txt` (`Uebersicht.txt` in German) inside `~/My Files`, updated quietly by the assistant so letters and documents stay searchable and versioned without showing technical dot-files in Folio.
  - Automatic **hourly / daily / weekly Btrfs snapshots** of `/home` via Snapper, readable without a password.

### 3. The `NoNewPrivs` + Snapshot Consent Pattern (`layer/still-*`)
Desktop AI apps (such as Electron-wrapped Codex/ChatGPT) launch child shells with the Linux kernel flag `NoNewPrivs=1`, which blocks every `setuid` binary including `sudo`.

Still solves this cleanly without weakening system security:

- **`still-sudo`** accepts only five strictly validated actions (`update`, `rollback <N>`, `printer <NAME> <URI>`, `install <PKG>`, `remove <PKG>`), rejects arbitrary shell commands and core system package removals, and checks reverse dependencies before removing anything.
- When called under `NoNewPrivs=1`, `still-sudo` hops cleanly into the user's `systemd --user` session (`NoNewPrivs=0`, full Wayland environment) via `systemd-run --user --wait --pipe --collect`.
- **`still-askpass`** displays a native GTK4 Layer-Shell password card with a **fixed sentence owned by Still itself** (callers cannot spoof the consent prompt).
- **`still-snapshot`** runs `omarchy-snapshot create` and verifies a strictly newer Btrfs `root` snapshot number exists before any package or system change proceeds.
- **`still-update`** and **`still-rollback`** provide single-command updates and boot-backend-aware rollbacks for both `systemd-boot` and `Limine`.

### 4. Clean Browser & Paperwork Stack
- **Firefox:** uBlock Origin pre-installed offline (removable anytime — nothing locked), strict tracking & cryptomining protection, pop-up blocking, zero telemetry/sponsored clutter, bookmarks toolbar always visible, plus automatic pacman hook sync on updates.
- **Document & printing toolkit:** LibreOffice Writer (first-run/tip dialogs suppressed), `python-docx`, `reportlab`, `pypdf`, `openpyxl`, `poppler`, `qpdf`, CUPS + Avahi mDNS network printer auto-discovery, and Simple Scan.

---

## Quick Start

Start from a stock **Omarchy 4.6+** installation (make sure your package lists are up to date via `omarchy-update` first).

```bash
git clone https://github.com/Chris79OG/still.git
cd still

# 1. Generate /etc/still/still.conf
sudo ./apply.sh

# 2. Set STILL_USER=<your-username> (and optionally STILL_LANG=de)
sudo "$EDITOR" /etc/still/still.conf

# 3. Apply the layer
sudo ./apply.sh

# 4. Verify every component
sudo ./check.sh
```

Log out and back in (or reboot) to enter the Still shell, open **ChatGPT** on the left sidebar, sign in, and try the five starter missions in `~/Downloads/Onboarding-Fun.txt`.

### Updating or Removing Still

```bash
# Re-apply cleanly (preserves any local edits you made in $HOME)
sudo ./apply.sh

# Reset layer-managed files back to repository defaults
sudo ./apply.sh --force

# Cleanly remove everything Still installed (keeps your user account, files, and /home/.snapshots)
sudo ./apply.sh --remove
```

---

## Bilingual Out of the Box (`en` / `de`)

Set `STILL_LANG=en` (default) or `STILL_LANG=de` in `/etc/still/still.conf`:

- Sidebar labels, Settings, Check Page shield, health dot, and password consent card switch cleanly.
- Firefox automatically installs the version-matched signed Mozilla German language pack when `STILL_LANG=de`.
- Companion `AGENTS.md`, `Dot-Prompt.txt`, `Onboarding-Fun.txt`, and `~/My Files` (`~/Meine Sachen`) match your chosen language.

---

## Optional: Key-Only Remote Helper SSH

If you are setting up a laptop for someone else and want optional LAN maintenance access, fill in `HELPER_SSH_KEY` (and optionally `HELPER_LAN_CIDR`) in `/etc/still/still.conf`. Leave `HELPER_SSH_KEY` empty and Still touches neither SSH nor user accounts.

---

## Repository Layout

```text
still/
├── apply.sh                 Idempotent, manifest-tracked installer & --remove
├── check.sh                 Live verification suite for every layer promise
├── still.conf.example       Configuration template (STILL_USER, STILL_LANG, optional SSH)
├── layer/                   still-sudo, still-askpass, still-snapshot, update/rollback,
│   ├── assistant/           config.toml + SOUL.md-inspired AGENTS.{en,de}.md
│   └── libreoffice/         Quiet first-run LibreOffice config
├── prompts/                 Ready-to-paste Dot prompt & playful onboarding (en + de)
└── shell/                   Quickshell sidebar/health plugins, Hyprland Lua, OFL fonts,
                             editorial colors.toml, and 3 curated ambient scene sets
```

---

## Credits & Licenses

- **Still** code and scripts: [MIT License](LICENSE).
- **Fonts:** Atkinson Hyperlegible Next and Young Serif — SIL Open Font License 1.1 (license files included in `shell/fonts/`).
- **Ambient Wallpapers (`shell/theme/backgrounds/`):** All 15 nature scene images (`meadow-01..05.jpg`, `lake-01..05.jpg`, `winter-01..05.jpg`) are original AI-generated artwork created specifically for Still, re-encoded without EXIF or embedded metadata, and released under CC0 1.0 / MIT.
- Built on top of [Omarchy](https://omarchy.org); companion voice inspired by Peter Steinberger's `SOUL.md` philosophy.
