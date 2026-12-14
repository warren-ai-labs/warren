#!/usr/bin/env python3
"""Sync Simple Icons (CC0) SVGs for WarrenDesktopProgram into Desktop Resources.

Usage:
    python3 scripts/sync-program-icons.py
"""

from __future__ import annotations

import concurrent.futures
import pathlib
import sys
import urllib.error
import urllib.request

SIMPLE_ICONS_VERSION = "14"
CDN_TEMPLATE = (
    f"https://cdn.jsdelivr.net/npm/simple-icons@{SIMPLE_ICONS_VERSION}/icons/{{slug}}.svg"
)

# All Simple Icons slugs bundled as `program-<slug>.svg`.
# Note: `program-kip.svg` is a custom Warren/Kip mark, and programs mapped to
# Kubai line icons in `WarrenDesktopProgram.kubaiIcon` (`curl`, `htop`,
# `composer`, `homebrew`, `podman`, `raylib`, `flask`, `mysql`, `postgresql`)
# are intentionally excluded here so broken/noisy small-size SVGs are not bundled.
SLUGS: list[str] = [
    # Existing 24 Simple Icons programs
    "nodedotjs",
    "bun",
    "deno",
    "npm",
    "pnpm",
    "yarn",
    "go",
    "rust",
    "gradle",
    "kotlin",
    "swift",
    "python",
    "uv",
    "ruby",
    "docker",
    "make",
    "git",
    "neovim",
    "vim",
    "zsh",
    "gnubash",
    "fishshell",
    "redis",
    # AI & LLM CLIs (beyond Warren's built-in agent providers)
    "googlegemini",
    "ollama",
    "huggingface",
    "githubcopilot",
    "warp",
    # Game engines & creative / native desktop tools
    "godotengine",
    "unity",
    "unrealengine",
    "bevy",
    "blender",
    "ffmpeg",
    "obsstudio",
    "xcode",
    "android",
    "androidstudio",
    # JS / TS frameworks, bundlers, cross-platform & testing
    "vite",
    "vitest",
    "jest",
    "cypress",
    "nextdotjs",
    "nuxt",
    "astro",
    "svelte",
    "remix",
    "webpack",
    "esbuild",
    "turborepo",
    "nx",
    "storybook",
    "electron",
    "tauri",
    "flutter",
    "dart",
    "expo",
    "react",
    "angular",
    "vuedotjs",
    "tailwindcss",
    "typescript",
    "biome",
    "eslint",
    "prettier",
    # Languages, compilers, frameworks & build tools
    "openjdk",
    "apachemaven",
    "c",
    "cplusplus",
    "cmake",
    "bazel",
    "zig",
    "elixir",
    "erlang",
    "php",
    "dotnet",
    "scala",
    "lua",
    "haskell",
    "ocaml",
    "r",
    "julia",
    "perl",
    "nixos",
    "poetry",
    "ruff",
    "jupyter",
    "django",
    "fastapi",
    "rubyonrails",
    "task",
    # Databases & data tools
    "sqlite",
    "mongodb",
    "clickhouse",
    "duckdb",
    "prisma",
    "drizzle",
    "supabase",
    "apachekafka",
    "elasticsearch",
    "graphql",
    # Cloud, containers, infra & networking
    "kubernetes",
    "helm",
    "terraform",
    "opentofu",
    "ansible",
    "nginx",
    "caddy",
    "cloudflare",
    "amazonwebservices",
    "googlecloud",
    "vercel",
    "flydotio",
    "tailscale",
    "ngrok",
    "github",
    "gitlab",
    # Editors, multiplexers, terminals, TUI & shells
    "helix",
    "gnuemacs",
    "vscodium",
    "zedindustries",
    "sublimetext",
    "tmux",
    "starship",
    "nushell",
    "wezterm",
    "alacritty",
]


def fetch_one(slug: str, out_dir: pathlib.Path) -> tuple[str, str]:
    dest = out_dir / f"program-{slug}.svg"
    if dest.exists() and dest.stat().st_size > 0:
        return slug, "cached"
    url = CDN_TEMPLATE.format(slug=slug)
    try:
        with urllib.request.urlopen(url, timeout=15) as resp:
            data = resp.read()
    except urllib.error.URLError as exc:
        return slug, f"ERROR: {exc}"
    if b"<svg" not in data:
        return slug, "ERROR: invalid SVG payload"
    dest.write_bytes(data)
    return slug, f"downloaded ({len(data)}B)"


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    out_dir = (
        repo_root
        / "Packages"
        / "Desktop"
        / "Sources"
        / "WarrenDesktop"
        / "Resources"
    )
    out_dir.mkdir(parents=True, exist_ok=True)

    unique_slugs = list(dict.fromkeys(SLUGS))
    errors: list[tuple[str, str]] = []
    downloaded = 0
    cached = 0

    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        futures = [pool.submit(fetch_one, slug, out_dir) for slug in unique_slugs]
        for fut in concurrent.futures.as_completed(futures):
            slug, status = fut.result()
            if status.startswith("ERROR"):
                errors.append((slug, status))
            elif status == "cached":
                cached += 1
            else:
                downloaded += 1

    print(
        f"Synced {len(unique_slugs)} icons "
        f"(downloaded={downloaded}, cached={cached}, errors={len(errors)})"
    )
    for slug, err in sorted(errors):
        print(f"  FAIL {slug}: {err}", file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
