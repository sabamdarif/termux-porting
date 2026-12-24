# Termux porting

An AI coding skill for help porting Linux apps to [Termux](https://github.com/termux/termux-packages),
updating packages or fixing failed builds.

## Install

```sh
npx skills add sabamdarif/termux-porting --skill termux-porting
```

## Example workspace

Start with the app's source folder (`foo/`) and your `termux-packages/` fork
side by side. Open their parent folder (`ports/`) in your coding agent.

> [!NOTE]
> It's not a heard requirement you can give the git repo URL, source archive link
> or just tell the package name if it's a well known package

```text
port-foo/
├── .agents
│   └── skills
│       └── termux-porting
├── foo/                        # Upstream source
│   └── patches/                # will be created by the agent
└── termux-packages/            # Your fork of termux-packages
    └── packages/
        └── foo/
            ├── build.sh
            └── 0001-fix-glob-on-bionic.patch
```

The agent creates `build.sh`. If the source needs a fix, the agent generates
the patch in `foo/patches/` and copies it next to `build.sh`.

## Example prompt

```
use the termux-porting skill to port the app in @foo/ to Termux.
```

> If the build fails, share the full log with the agent. And go on loop until it fixed.

Licensed under [GPL-3.0](LICENSE).
