# GObject Introspection (GIR) porting

The package-builder Docker container cross-compiles packages for Android.
The GIR scanner (`g-ir-scanner`) needs to run the compiled code to generate
introspection data. The build host cannot run these Android binaries directly.

The user generates XML files on a Linux PC. The Termux builder reads those
files during cross-compilation.

## When a package needs GIR

Look for signs that the package needs GIR.

- `meson.build` or `CMakeLists.txt` calls `gnome.generate_gir()` or `g_ir_scanner`
- The Arch PKGBUILD has `gobject-introspection` in `makedepends`
- The package installs any `.gir` or `.typelib` file
- Another package depends on this package's `.typelib` for runtime bindings

## GIR setup in `build.sh`

For a new port with an unversioned `gir/` directory, use these
[build settings](build-variables.md#package-build-script-variables-buildsh).

```bash
TERMUX_PKG_BUILD_DEPENDS="g-ir-scanner, glib-cross"

TERMUX_PKG_VERSIONED_GIR=false
```

Call the [setup helpers](build-functions.md#cross-compilation-helpers) before configuration.

```bash
termux_step_pre_configure() {
	termux_setup_gir
	termux_setup_glib_cross_pkg_config_wrapper
}
```

Keep an existing port's directory layout. Check the
[versioned GIR setting](build-variables.md#package-build-script-variables-buildsh)
before copying files.

## Generating GIR XML on Linux

Give the user commands for their Linux PC. The user runs the native build
and collects the XML files. Use the source root as the working directory
for each step.

### Step 1. Install dependencies

Check the user's Linux distribution. If it is unknown, ask which distribution
they use. Look at the package's `build.sh` and map the Termux dependencies to
the system's package names. Give the commands to install the dependencies.
The commands below show what a GTK4 app can need.

**Ubuntu/Debian**

```bash
sudo apt install \
  libglib2.0-dev libgtk-4-dev libpango1.0-dev libadwaita-1-dev \
  gobject-introspection libgirepository1.0-dev \
  meson ninja-build
```

**Arch**

```bash
sudo pacman -S glib2 gtk4 pango libadwaita gobject-introspection meson ninja
```

**Fedora**

```bash
sudo dnf install \
  glib2-devel gtk4-devel pango-devel libadwaita-devel \
  gobject-introspection-devel meson ninja-build
```

### Step 2. Build with save-temps

**For Meson packages**

```bash
export GI_SCANNER_DEBUG=save-temps
meson setup builddir
ninja -C builddir
```

**For CMake packages**

```bash
export GI_SCANNER_DEBUG=save-temps
cmake -B builddir -DCMAKE_BUILD_TYPE=Release
cmake --build builddir
```

### Step 3. Collect and check the XML files

Each `tmp-introspected*` directory should have a C file and an XML file
for one namespace. Copy the XML using the C file's base name. For example,
`Foo-1.0.c` gives `Foo-1.0.xml`.

Set `dest` to the package's GIR directory. For versioned files, include
the version below `gir/`. This Bash example handles nested build directories
and multiple namespaces.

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

Match any skipped files by namespace and copy each pair separately. Wait
for the user to confirm that all expected files are present.

## Troubleshooting GIR

### `g-ir-scanner: error: can't resolve libraries to shared libraries`

Ask the user to add the native library output directory to `LD_LIBRARY_PATH`
for the scanner. If the scanner requires installed files, have the user
install the native build first.

### `ERROR: g-ir-scanner failed with status 1`

This error often means a dependency header is missing. Check the full scanner
log for missing headers or symbols. Install the corresponding development
package on the user's Linux PC.

### `No tmp-introspected* directories found`

Check whether `GI_SCANNER_DEBUG=save-temps` was set before the build. If it
was missing, ask the user to set it and rebuild from a clean directory.

```bash
export GI_SCANNER_DEBUG=save-temps
ninja -C builddir -t clean
ninja -C builddir
```

### Missing `.typelib` after a successful build

Compare the XML names and location from Step 3 with the names and layout
expected by `termux_setup_gir`.
