# build_recipes (Blood v0.0.21)

Offline port of `tools/build_recipes.py`. The Python script stays the reference implementation and is unchanged.

Blood `pkg/http` TLS is unaudited pre-alpha. This binary only implements the saved-HTML mode. Live HTTPS fetch stays in `tools/build_recipes.py` (or a wrapper that writes `<slug>.html` and `items/<id>.html`, then calls this binary).

## Build

Requires Blood `0.0.21` and Clang 16+ (`BLOOD_CC`).

```sh
cd tools/build_recipes_blood
blood test
blood check
blood lint
blood build --release -o ./build_recipes
```

## Usage

From the repository root, with pages saved as `<slug>.html` for the nine professions and enchanting item pages as `items/<id>.html`:

```sh
python3 tools/build_recipes.py path/to/html-dir
tools/build_recipes_blood/build_recipes path/to/html-dir
```

Both write `Crafting/Catalog.lua`. Stdout is one line per profession plus `wrote <abs Catalog.lua> (N recipes)`. A profession that yields 0 recipes exits non-zero with `no item-making recipes parsed for <slug>`.

Do not commit scraped HTML. Keep fixture copies under `/tmp/recipes-bench/`.

## Head-to-head (same `/tmp/recipes-bench`, 10 runs, release Blood binary)

Host: Linux x86-64, Blood 0.0.21, CPython 3.12.3. Warmup run discarded. Wall clock includes process start, HTML parse, and writing `Catalog.lua`. Peak RSS is median of 3 `/proc/<pid>` `VmHWM` samples.

| Implementation | median ms | min ms | max ms | peak RSS | size |
|---|---:|---:|---:|---:|---:|
| `python3 tools/build_recipes.py` | 335.0 | 281.6 | 395.4 | 31200 KB | script 10353 B (+ CPython 8020928 B) |
| Blood `--release` binary | 24.0 | 22.5 | 34.4 | 7828 KB | 522584 B |

`cmp` of the two `Catalog.lua` outputs exited 0 (byte-for-byte identical, 2018 recipes).
