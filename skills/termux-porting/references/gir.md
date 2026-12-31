# GObject Introspection porting

During cross-compilation in Docker, `g-ir-scanner` normally compiles and runs a small target binary to introspect GObject types. Because the Linux build host cannot execute Android binaries directly, Termux uses pre-generated GIR XML files that the user creates natively on a Linux PC.

## When a package needs GIR

Look for any of these signs:

- `meson.build` or `CMakeLists.txt` calls `gnome.generate_gir()` or `g_ir_scanner`
- An official distribution recipe lists `gobject-introspection` in its build dependencies
- The package installs `.gir` or `.typelib` files
- Another Termux package needs this package's `.typelib` for language bindings at runtime

## GIR setup in `build.sh`

For a new port using an unversioned `gir/` folder (see [`TERMUX_PKG_VERSIONED_GIR`](build-variables.md#language-and-framework-variables)):

```bash
TERMUX_PKG_BUILD_DEPENDS="g-ir-scanner, glib-cross"
TERMUX_PKG_VERSIONED_GIR=false

termux_step_pre_configure() {
	termux_setup_gir
	termux_setup_glib_cross_pkg_config_wrapper
}
```

For an existing port, preserve its current `gir/` directory layout (`gir/<version>/` when `TERMUX_PKG_VERSIONED_GIR=true`, or `gir/` when `false`) before copying XML files.

## Generating GIR XML on Linux

Give the user the commands below to run on their Linux PC from the extracted upstream source root. Wait for them to confirm all expected XML files are copied before continuing to the Termux build.

### Step 1. Install dependencies

Ask which Linux distribution the user runs if you do not know it. Map the package's dependencies from `build.sh` to that distro's development packages. Example for a GTK4 app:

**Ubuntu / Debian:**

```bash
sudo apt install \
  libglib2.0-dev libgtk-4-dev libpango1.0-dev libadwaita-1-dev \
  gobject-introspection libgirepository1.0-dev \
  meson ninja-build
```

**Arch Linux:**

```bash
sudo pacman -S glib2 gtk4 pango libadwaita gobject-introspection meson ninja
```

**Fedora:**

```bash
sudo dnf install \
  glib2-devel gtk4-devel pango-devel libadwaita-devel \
  gobject-introspection-devel meson ninja-build
```

### Step 2. Build with `save-temps`

Setting `GI_SCANNER_DEBUG=save-temps` tells `g-ir-scanner` to keep the temporary directories containing the generated XML files.

**Meson:**

```bash
export GI_SCANNER_DEBUG=save-temps
meson setup builddir
ninja -C builddir
```

**CMake:**

```bash
export GI_SCANNER_DEBUG=save-temps
cmake -B builddir -DCMAKE_BUILD_TYPE=Release
cmake --build builddir
```

### Step 3. Collect and check the XML files

Each `tmp-introspected*` directory normally contains one `.c` file and one `.xml` file for a single namespace. Copy each `.xml` file using the matching `.c` file's base name (for example, `Foo-1.0.c` maps to `Foo-1.0.xml`).

Set `dest` to the package's GIR folder (append `/<version>` when `TERMUX_PKG_VERSIONED_GIR=true`):

```bash
dest=../termux-packages/x11-packages/foo/gir
mkdir -p "$dest"
shopt -s nullglob
find builddir -type d -name 'tmp-introspected*' -print0 |
  while IFS= read -r -d '' dir; do
    sources=("$dir"/*.c)
    files=("$dir"/*.xml)
    if (( ${#sources[@]} != 1 || ${#files[@]} != 1 )); then
      printf 'Check the files in %s\n' "$dir" >&2
      continue
    fi
    name=${sources[0]##*/}
    cp "${files[0]}" "$dest/${name%.c}.xml"
  done
ls "$dest"
```

If any directory was skipped because it had multiple files, match each `.c` and `.xml` pair by namespace manually. Wait for the user to confirm all expected XML files exist in `$dest`.

## Troubleshooting GIR

- **`g-ir-scanner: error: can't resolve libraries to shared libraries`.** Add the native build's library output directory to `LD_LIBRARY_PATH` (or install the native build locally first if the scanner expects installed paths).
- **`ERROR: g-ir-scanner failed with status 1`.** Usually a missing development header on the Linux host. Inspect the full scanner log and install the missing `-dev` / `-devel` package.
- **`No tmp-introspected* directories found`:** `GI_SCANNER_DEBUG=save-temps` was not exported before compilation. Export it, clean, and rebuild:

```bash
export GI_SCANNER_DEBUG=save-temps
ninja -C builddir -t clean
ninja -C builddir
```

- **Missing `.typelib` after a successful Termux build.** Compare the XML filenames and directory layout in `gir/` against what `termux_setup_gir` and `TERMUX_PKG_VERSIONED_GIR` expect.
