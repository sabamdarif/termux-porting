# Termux porting

An AI coding skill for porting Linux apps to [Termux](https://github.com/termux/termux-packages),
updating packages and fixing failed builds.

The agent checks dependencies, writes `build.sh` and creates patches.
You run the build and test the package on Android.

## Install

```sh
npx skills add sabamdarif/termux-porting --skill termux-porting
```

## Use

Open the folder that contains your `termux-packages` fork in your coding
agent. For a new port, put the app's source folder next to the fork.

Try a prompt like this.

> Use the termux-porting skill to port the app in `foo/` to Termux.

If the build fails, share the full log with the agent.

See the [porting workflow](skills/termux-porting/SKILL.md) and
[PR checklist](skills/termux-porting/references/pr-checklist.md).

Licensed under [GPL-3.0](LICENSE).
