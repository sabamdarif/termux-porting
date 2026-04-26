# GObject Introspection (GIR) Porting Reference

GIR cannot be cross-compiled directly inside the package-builder Docker container.
The scanner (`g-ir-scanner`) needs to **run** the compiled code to introspect it,
which means it must execute ARM binaries — impossible on the x86_64 build host.

The solution is to generate the `.xml` dump files on a **native Linux PC** first,
then commit them into the package folder so the builder can use them without running
the scanner.

---

## When Does a Package Need GIR?

A package needs GIR handling when:
- `build.sh` has `TERMUX_PKG_DISABLE_GIR=false` (or it's unset)
- The package installs any `.gir` or `.typelib` file
- `meson.build` or `CMakeLists.txt` calls `g_ir_scanner` or `gnome.generate_gir()`
- `TERMUX_PKG_BUILD_DEPENDS` includes `g-ir-scanner`

Always set in `build.sh`:
```bash
TERMUX_PKG_VERSIONED_GIR=false
TERMUX_PKG_DISABLE_GIR=false
```

And in `termux_step_pre_configure`:
```bash
termux_step_pre_configure() {
    termux_setup_gir
    termux_setup_glib_cross_pkg_config_wrapper  # if package also uses GLib
}
```

---

## Step-by-Step: Generating GIR XML on a Linux PC

### 1 — Install all package dependencies

Give the user exact install commands. Example for a GNOME package on Ubuntu/Debian:
```bash
sudo apt install \
  libglib2.0-dev libgtk-3-dev libpango1.0-dev \
  gobject-introspection libgirepository1.0-dev \
  meson ninja-build
```

For Arch:
```bash
sudo pacman -S glib2 gtk3 pango gobject-introspection meson ninja
```

### 2 — Configure the build with `GI_SCANNER_DEBUG=save-temps`

```bash
export GI_SCANNER_DEBUG=save-temps
meson setup builddir
cd builddir
ninja
```

For CMake-based packages:
```bash
export GI_SCANNER_DEBUG=save-temps
cmake -B builddir -DCMAKE_BUILD_TYPE=Release
cmake --build builddir
```

### 3 — Find the temp directories

After the build, look for directories named `tmp-introspectedXXXXXXXX` inside the build folder:
```bash
find builddir -name 'tmp-introspected*' -type d
```

Each directory corresponds to one `.gir` file being generated.

### 4 — Extract the XML dump

Inside each `tmp-introspectedXXXXXXXX/` directory there will be:
- A `.c` file (e.g. `Foo-1.0.c`)
- A `Foo-1.0.dump` file (or similar)

Rename the dump file to match the `.c` file but with `.xml` extension:
```bash
# Example: tmp-introspected12345678/
# Contains: Foo-1.0.c and Foo-1.0.dump
mv tmp-introspected12345678/Foo-1.0.dump tmp-introspected12345678/Foo-1.0.xml
```

Repeat for every `tmp-introspected*` directory found.

### 5 — Place the XML files into the package folder

Create the GIR directory in the package folder:
```bash
mkdir -p ~/termux-packages/packages/foo/gir/${TERMUX_PKG_VERSION}/
```

If the version has an epoch (e.g. `2:1.0.0`), use only the part after the colon:
```bash
mkdir -p ~/termux-packages/packages/foo/gir/1.0.0/
```

Copy the XML files in:
```bash
cp tmp-introspected*/Foo-1.0.xml \
   ~/termux-packages/packages/foo/gir/1.0.0/
```

The build system picks them up automatically during `termux_step_configure`.

---

## Multiple GIR Files

A package that exports several GObject namespaces will have multiple
`tmp-introspected*` dirs — one per namespace. Process each one:

```bash
find builddir -name 'tmp-introspected*' -type d | while read dir; do
    dump=$(ls "$dir"/*.dump 2>/dev/null | head -1)
    if [ -n "$dump" ]; then
        base="${dump%.dump}"
        cp "$dump" "${base}.xml"
        echo "Prepared: ${base}.xml"
    fi
done
```

Then copy **all** resulting `.xml` files into `gir/${VERSION}/`.

---

## Troubleshooting GIR

### `g-ir-scanner: error: can't resolve libraries to shared libraries`
The scanner can't find the just-built `.so`. Make sure you ran `ninja install`
(or `make install`) before the scanner step, or that `LD_LIBRARY_PATH` includes
the build output directory.

### `ERROR: g-ir-scanner failed with status 1`
Usually a missing dependency header. Check the full scanner log — it will say
which header or symbol is missing. Install the corresponding `-dev` package on
your Linux PC.

### `No tmp-introspected* directories found`
`GI_SCANNER_DEBUG=save-temps` was not set before the build. Clean and rebuild:
```bash
export GI_SCANNER_DEBUG=save-temps
ninja -C builddir -t clean
ninja -C builddir
```

### Package builds fine in Termux builder but `.typelib` is missing
The XML was placed in the wrong version folder. Double-check:
```bash
ls ~/termux-packages/packages/foo/gir/
# Should match $TERMUX_PKG_VERSION (without epoch prefix)
```

### `TERMUX_PKG_VERSIONED_GIR` — when to set it true
Leave it `false` (the default for new ports). Set to `true` only if the package
already exists in Termux with versioned GIR files and you need to maintain
backward compatibility.
