---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 3600
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

gfxstream fails to build on darwin, there's https://github.com/NixOS/nixpkgs/issues/607201 with a suggested overlay. Add an overlay for it.
