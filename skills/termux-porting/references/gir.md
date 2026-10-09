# GObject Introspection (GIR) Porting Reference

GIR cannot be cross-compiled directly inside the package-builder Docker container.
The scanner (`g-ir-scanner`) needs to **run** the compiled code to introspect it,
which means it must execute ARM binaries — impossible on the x86_64 build host.

The solution is to generate the `.xml` dump files on the **user's native Linux PC**,
then place them into the package folder so the builder can use them without running
the scanner.

---

## When Does a Package Need GIR?

A package needs GIR handling when any of these are true:

- `meson.build` or `CMakeLists.txt` calls `gnome.generate_gir()` or `g_ir_scanner`
- The Arch PKGBUILD has `gobject-introspection` in `makedepends`
- The package installs any `.gir` or `.typelib` file
- Another package depends on this package's `.typelib` for runtime bindings

---

## build.sh Setup

Always add these to `build.sh` for GIR packages:

```bash
TERMUX_PKG_BUILD_DEPENDS="g-ir-scanner, glib-cross"

TERMUX_PKG_VERSIONED_GIR=false
TERMUX_PKG_DISABLE_GIR=false
```

And in `termux_step_pre_configure`:

```bash
termux_step_pre_configure() {
    termux_setup_gir
    termux_setup_glib_cross_pkg_config_wrapper
}
```

`TERMUX_PKG_VERSIONED_GIR=false` means the XML files go in `<pkgname>/gir/`
(not `<pkgname>/gir/<version>/`). This is the standard for new ports.

---

## Generating GIR XML — User-Guided Workflow

The AI cannot generate these files — it requires building and running the package
natively on the user's Linux PC. Walk the user through every step.

### Step 1 — Tell the user what to install

Look at the package's `build.sh` to find all its dependencies. Translate those
Termux package names to the user's system package names.

**Detect the user's system first:**

> "What Linux distro are you on? (Ubuntu/Debian, Arch, Fedora, etc.)"

Then give exact install commands. Example for a GTK4 app:

**Ubuntu/Debian:**

```bash
sudo apt install \
  libglib2.0-dev libgtk-4-dev libpango1.0-dev libadwaita-1-dev \
  gobject-introspection libgirepository1.0-dev \
  meson ninja-build
```

**Arch:**

```bash
sudo pacman -S glib2 gtk4 pango libadwaita gobject-introspection meson ninja
```

**Fedora:**

```bash
sudo dnf install \
  glib2-devel gtk4-devel pango-devel libadwaita-devel \
  gobject-introspection-devel meson ninja-build
```

Adjust the list based on what the specific package actually needs — read its
`TERMUX_PKG_DEPENDS` and `TERMUX_PKG_BUILD_DEPENDS` and map each to the user's
distro package names.

### Step 2 — Tell the user to build with save-temps

The user should already have the package source directory from Step 0 of the
main workflow. Tell them:

> "Go to your package source directory and run these commands:"

**For Meson packages:**

```bash
cd <package-source-dir>
export GI_SCANNER_DEBUG=save-temps
meson setup builddir
cd builddir
ninja
```

**For CMake packages:**

```bash
cd <package-source-dir>
export GI_SCANNER_DEBUG=save-temps
cmake -B builddir -DCMAKE_BUILD_TYPE=Release
cmake --build builddir
```

### Step 3 — Tell the user to find and extract the XML

> "After the build finishes, look for temporary directories in the build folder:"

```bash
find builddir -name 'tmp-introspected*' -type d
```

> "Inside each `tmp-introspectedXXXXXXXX/` directory you'll find:
>
> - A `.c` file (e.g. `Foo-1.0.c`)
> - An `.xml` file
>
> Rename the `.xml` file to match the `.c` file name. For example if you see
> `Foo-1.0.c` and some other `.xml` file, rename it to `Foo-1.0.xml`."

### Step 4 — Tell the user to place the XML files

> "Now create the gir folder and copy the XML files there:"

```bash
mkdir -p <path-to-termux-packages>/x11-packages/<pkgname>/gir/
cp builddir/tmp-introspected*/Foo-1.0.xml \
   <path-to-termux-packages>/x11-packages/<pkgname>/gir/
```

Replace `x11-packages` with `packages` or `root-packages` as appropriate.

### Step 5 — Wait for confirmation

> "Let me know when you're done — say 'done' and I'll verify the files are in place."

**When the user says done:** verify by checking the gir folder exists and contains
the expected `.xml` files:

```bash
ls <path-to-termux-packages>/x11-packages/<pkgname>/gir/
```

If the files are there, continue with the rest of the porting workflow.
If not, ask the user what went wrong and help troubleshoot.

---

## Multiple GIR Files

A package that exports several GObject namespaces will have multiple
`tmp-introspected*` directories — one per namespace. The user must process each one:

```bash
find builddir -name 'tmp-introspected*' -type d | while read dir; do
    c_file=$(ls "$dir"/*.c 2>/dev/null | head -1)
    xml_file=$(ls "$dir"/*.xml 2>/dev/null | head -1)
    if [ -n "$c_file" ] && [ -n "$xml_file" ]; then
        base=$(basename "${c_file%.c}")
        cp "$xml_file" "<path-to-termux-packages>/x11-packages/<pkgname>/gir/${base}.xml"
        echo "Placed: ${base}.xml"
    fi
done
```

---

## Troubleshooting GIR

### `g-ir-scanner: error: can't resolve libraries to shared libraries`

The scanner can't find the just-built `.so`. Make sure `ninja install` ran
(or `make install`), or set `LD_LIBRARY_PATH` to include the build output directory.

### `ERROR: g-ir-scanner failed with status 1`

Usually a missing dependency header. Check the full scanner log — it will say
which header or symbol is missing. Install the corresponding `-dev` package on
the user's Linux PC.

### `No tmp-introspected* directories found`

`GI_SCANNER_DEBUG=save-temps` was not set before the build. Clean and rebuild:

```bash
export GI_SCANNER_DEBUG=save-temps
ninja -C builddir -t clean
ninja -C builddir
```

### Package builds fine in Termux builder but `.typelib` is missing

The XML files were placed in the wrong folder. Verify:

```bash
ls <termux-packages>/x11-packages/<pkgname>/gir/
# Should contain .xml files like Foo-1.0.xml
```

### `TERMUX_PKG_VERSIONED_GIR` — when to set it true

Leave it `false` for new ports (XML files go in `<pkgname>/gir/`).
Set to `true` only if the package already exists in Termux with versioned GIR
files in `<pkgname>/gir/<version>/` and you need backward compatibility.
