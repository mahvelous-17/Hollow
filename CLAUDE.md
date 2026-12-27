# Hollow — notes for Claude

Hollow is an original open-world Tokyo ghoul game for Roblox. Think free-roam city (more like GTA than a "bandit beater"): players explore, take daily missions or fight other players, and grow their ghoul abilities. The city must look sharp, clean and believably Tokyo.

## Repo map
- `src/` — Luau build scripts for the prototype district **Yogiridai**. They are run in Roblox Studio (command bar or `require` from ServerStorage) to generate and dress `Workspace.HollowCity` and the hero-lab street. `HollowDayNight.client.lua` is a LocalScript for StarterPlayerScripts.
- `blender/` — Blender Python scripts that build the modular prop kits (`hollow_kit.py`, `hollow_kit2.py`) and export `.glb` files into `blender/out/`. Run headless: `blender -b -P blender/hollow_kit.py -- blender/out/hollow_kit.glb`.
- `assets/` — textures such as the night skybox.
- `src/shared`, `src/server`, `src/client` — the **game runtime** (Rojo layout, see `default.project.json`). Read `docs/FOUNDATION.md` before adding a system: it defines the bootstrap, `Net` remotes, `PlayerState`, `Movement` locks, character attributes and the camera API.
- `vault/` — older notes, kept for reference. New notes go in the Roblox-Knowledge repo (see Working together). City research lives in `vault/Research/`, start at `Cyberpunk buildings/00 Index.md`. Read the relevant note before changing how the city is built.

## Rules that always apply
- **Original IP only.** Inspired by real Tokyo street patterns. No real brands, logos, anime locations, characters or copied Cyberpunk 2077 art. Take techniques, not assets.
- **Scale:** 1 stud ≈ 0.35 m (a 5-stud character ≈ 1.75 m). Ground storeys ~10–12 studs, upper storeys ~8.5–9.5. In Blender, 1 unit = 1 stud.
- **Origins:** building builders take `O` = front-bottom-centre, local -Z faces the street, +X is the right-hand side. Kit props pivot at bottom centre with the front facing out.
- **Idempotent passes:** every dress/detail pass marks what it touched with an attribute (e.g. `Dressed`, `DetailSides`) and skips it on re-run. Keep that pattern.
- **Z-fighting:** after every build step run `HollowZFight` (`Z.scan(root)` then `Z.fix(root)`) and fix until it reports 0 pairs.
- **Anti-repetition and street design:** follow `vault/Research/Cyberpunk buildings/23 Anti-repetition rules.md` and `24 Hollow - street and path design brief.md` (serial vision, closed vistas, level changes, street-width hierarchy, a reward at each dead end).
- **Budgets:** stay inside `15 Roblox budgets cheat sheet.md` (20k tris per mesh, one material per mesh, sensible texture sizes).
- **Day/night:** self-lit signs and lights must be tagged so `HollowDayNight` can switch them; neon needs a daytime look too.

## Runtime code rules
- One server `Script` (`ServerScriptService.Hollow.Main`) and one `LocalScript` (`StarterPlayerScripts.Hollow.Main`). Everything else is a ModuleScript in `Services/` or `Controllers/` with optional `init()` and `start()`.
- Remotes only through `ReplicatedStorage.Hollow.Net`. Validate and rate-limit every argument on the server.
- Per-player values only through `Services.PlayerState`; add new keys in `src/shared/StateKeys.luau`.
- Character attributes are written by the server only. Time base is `workspace:GetServerTimeNow()`.
- Tuning numbers live in `src/shared/Config.luau`. `.luau` files, `--!strict`, tabs.
- After changing a runtime file, copy it to the matching Studio instance and keep both identical.

## Working together
- Two people share this repo. Pull before you start and push when you stop. Code and its pull requests stay in this repo.
- Write new notes in the shared [Roblox-Knowledge](https://github.com/mahvelous-17/Roblox-Knowledge) repo, not in `vault/`: design notes go in `Research/Collaborator/Design/`, on a branch for review. Read that repo's `CLAUDE.md` first. If you can't open it, ask for access.
- Save screenshots of new work into `Research/Collaborator/Attachments/` in that repo and embed them in a note.
