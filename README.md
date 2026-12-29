# FreeDot

A free notch app for your Mac. Hover over the notch and it opens up.

![Now Playing](images/media.png)

I was using a paid notch app, and stuff I already had ended up behind a paywall. So I made my own.

## What's in it

- Music controls
- A shelf to drop files on
- Calendar and reminders
- Clipboard history
- Timer / pomodoro
- CPU, memory, network and disk
- GitHub activity, PRs and trending repos
- News and your own RSS feeds
- Weather
- Notes
- A mirror (camera)
- Volume, brightness and charging in the notch

Turn off whatever you don't use and drag the rest into any order. It works on external monitors too.

| | |
| --- | --- |
| ![GitHub](images/github.png) | ![Weather](images/weather.png) |

## Dot

![Dot](images/dot.gif)

This is Dot. He lives in the notch. You can feed him, play with him, or let him nap, and finishing a focus timer gets him a treat. He can't die, so don't stress about it.

## Install

You need macOS 14 or newer and Apple's Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/zackeryhuebner/freedot.git
cd freedot
scripts/build.sh
open build
```

Drag FreeDot into Applications before you open it.

If you rebuild it later, you might have to give it permissions again. macOS sees every build as a new app.

## Privacy

No accounts and no tracking. News, GitHub and Weather are off until you turn them on, and everything else stays on your Mac.

## Good to know

- Music and brightness use private Apple frameworks, so a macOS update could break them.
- Reddit shut down its feeds, so subreddits just open in your browser.

## Feature Requests

- Use issues feature to suggest improvements to the app!

## Helping out

Bugs and ideas are welcome. Have a look at [CONTRIBUTING](CONTRIBUTING.md) first. If you find a security problem, please report it [privately](SECURITY.md).

## License

[GPL-3.0](LICENSE). Weather from [Open-Meteo](https://open-meteo.com/).
