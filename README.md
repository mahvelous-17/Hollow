# Hollow

An open-world Tokyo ghoul game for Roblox.

## Repo layout
| Folder | What it is |
| --- | --- |
| `src/shared`, `src/server`, `src/client` | Game runtime (player state, movement, camera, HUD). See [docs/FOUNDATION.md](docs/FOUNDATION.md) |
| `src/*.lua` | Luau scripts that build and dress the prototype city in Roblox Studio |
| `blender/` | Blender Python scripts for the modular building kits, plus exported `.glb` kits and previews in `out/` |
| `assets/` | Textures, such as the night skybox |
| `vault/` | Shared Obsidian vault (notes, research, screenshots) |

## Shared Obsidian vault

All design notes and research live in [`vault/`](vault/). It is a normal Obsidian vault, so both of you can open it and edit the same notes, with Git keeping you in sync.

### First-time setup (each person)
1. Clone this repo: `git clone https://github.com/mahvelous-17/hollow.git`
   (or use GitHub Desktop: File → Clone repository).
2. In Obsidian choose **Open folder as vault** and pick the `vault` folder inside the clone (not the repo root).
3. Optional but recommended: in Obsidian go to Settings → Community plugins, turn them on, and install **Git** (by Vinzent). It can pull when Obsidian opens and commit and push every few minutes, so you never have to touch the command line.

### Everyday flow
- **Pull before you start** (Git plugin: "Pull", or GitHub Desktop: "Fetch/Pull").
- Write notes as normal.
- **Commit and push when you stop** (Git plugin: "Commit-and-sync").
- If you both edited the same note at once Git may report a conflict. Open the note, keep the text you want, delete the `<<<<<<<`, `=======`, `>>>>>>>` lines, then commit again.

### Layout
| Folder | What goes there |
| --- | --- |
| `vault/Home.md` | Start page |
| `vault/Research/` | Research notes (start at `Cyberpunk buildings/00 Index.md`) |
| `vault/Attachments/` | Images. Pasted images land here automatically |
| `vault/Inbox/` | New, unsorted notes |

Your own window layout (`.obsidian/workspace.json`) is not shared, so opening different tabs won't cause conflicts.
