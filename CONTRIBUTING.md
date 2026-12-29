# Helping out

Thanks for taking a look! This is a small project I work on in my free time, so replies can take a few days.

## Found a bug?

Open an issue and tell me:

- what you clicked and what happened
- your macOS version and which Mac you have
- your FreeDot version (right-click the app, then Get Info)

If it crashed, the report in Console under Crash Reports helps a lot. Check it for anything personal before you post it.

## Have an idea?

Open an issue before you build something big, so you don't spend time on something that won't fit.

A few things I want to keep true:

- everything stays free
- nothing goes online unless you turn it on
- no accounts and no tracking
- Dot never nags you

## Changing the code

```bash
scripts/build.sh check
build/check/FreeDot.app/Contents/MacOS/FreeDot --self-test
```

The test opens and closes the notch on your screen for about half a minute. Everything should say `ok`.

Then open a pull request that says what you changed and why. Keep it to one thing if you can.

By contributing, you agree your code is shared under the [GPL-3.0](LICENSE). Please also follow the [code of conduct](CODE_OF_CONDUCT.md).
