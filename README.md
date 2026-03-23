# MountTracker

A World of Warcraft addon for **The War Within / Midnight** that tracks your mount usage — distance traveled, ride count, time spent, and per-mount statistics.

![WoW](https://img.shields.io/badge/WoW-Midnight%2012.0-blue) ![License](https://img.shields.io/badge/license-MIT-green)

## Features

- 📏 **Distance Tracking** — Tracks distance traveled in yards/miles while mounted, updated in real-time
- 🐴 **Per-Mount Stats** — Distance, ride count, total time, and last ridden for every mount you use
- 🏆 **Mount Leaderboard** — See which mounts you've ridden the farthest, with gold/silver/bronze rankings
- 📖 **Ride Log** — Scrollable history of your last 500 rides with timestamps
- 🎲 **Random Mount** — Summon a random mount from your entire collection with one click
- 🐻 **Druid Travel Form** — Tracks Travel Form alongside regular mounts
- 📊 **Session Stats** — Live-updating stats for your current play session
- 🗺️ **Minimap Button** — Draggable minimap icon with quick stat tooltip

## Installation

1. Download or clone this repository
2. Copy the `MountTracker` folder to your WoW AddOns directory:
   ```
   World of Warcraft/_retail_/Interface/AddOns/MountTracker/
   ```
3. Restart WoW or type `/reload` in-game
4. You'll see a minimap button and a load message in chat

## Commands

| Command | Description |
|---|---|
| `/mntrack` | Toggle the stats window |
| `/mntrack random` | Summon a random mount from your collection |
| `/mntrack macro` | Create an action bar macro for random mount |
| `/mntrack log` | Print your last 10 rides to chat |
| `/mntrack reset` | Reset all tracking data (with confirmation) |
| `/mntrack help` | Show all available commands |

## Screenshots

*Coming soon — open the addon in-game and take some screenshots!*

## How It Works

- **Mount detection**: Listens for `UNIT_AURA` events and checks `IsMounted()` to detect mount/dismount transitions
- **Distance calculation**: Polls `C_Map.GetPlayerMapPosition()` every 0.1 seconds while mounted, converts map-unit deltas to yards using map scale data
- **Druid support**: Listens for `UPDATE_SHAPESHIFT_FORM` and checks the active form's spell ID against Travel Form (783)
- **Data persistence**: All stats are stored in `SavedVariables` (`MountTrackerDB`) and persist across sessions/relogs

## File Structure

```
MountTracker/
├── MountTracker.toc        # Addon manifest
├── MountTracker.lua         # Core tracking engine
├── MountTrackerUI.lua       # UI (minimap button, stats window, leaderboard, log)
├── README.md
├── LICENSE
└── .gitignore
```

## Contributing

Pull requests and issues are welcome! If you find a bug or have a feature request, please open an issue.

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
