# CORemake — Networking Foundation (COR-9)

Godot 4.7 project implementing [COR-9](https://wanderingnerds.atlassian.net/browse/COR-9): the
ENetMultiplayerPeer server/client architecture, per the research on the
[Networking Foundation](https://wanderingnerds.atlassian.net/wiki/spaces/GD/pages/2883585/Networking+Foundation)
Confluence page.

## What's here

```
CORemake/
├── project.godot          # Godot 4.7 project file, autoloads Network
├── autoload/
│   └── network.gd          # Singleton: host_game(), join_game(), peer signals
└── scenes/
    ├── main.tscn            # Test UI: host/join controls + connected-peer list
    └── main.gd
```

`Network` (autoload/network.gd) is the only piece of gameplay-relevant code.
`scenes/main.*` is a throwaway test harness to exercise it visually — it will
be replaced by the real login/character-select screens (COR-43).

## Opening the project

1. Install Godot 4.7 (stable) if you don't have it: https://godotengine.org/download
2. Open Godot, choose **Import**, and select this folder's `project.godot`.
3. Press F5 (or the Play button) to run `scenes/main.tscn`.

## Testing host/join locally

You need two running instances to see a real connection:

1. In the Godot editor, run the project once (F5) — click **Host Game**.
   You should see "You (server) (id 1)" appear in the list.
2. Export the project or run a second editor instance
   (`godot --path . scenes/main.tscn` from a terminal works well), leave the
   IP as `127.0.0.1`, and click **Join Game**.
3. Both windows should now show two peers in the list, and the console
   (Output panel) will log `Network: peer connected -> 2` on the host and
   `Network: connected. My peer id = 2` on the client.

Killing either window should print the corresponding
`peer_disconnected` / `server_disconnected` log line in the other.

## What's implemented vs. what's next

Implemented (COR-9):
- Listen-server hosting via `ENetMultiplayerPeer.create_server()`
- Client connection via `ENetMultiplayerPeer.create_client()`
- Signal wiring for connect/disconnect/failure on both sides
- `Network.is_server()` helper (checks `multiplayer.is_server()`, not a
  hardcoded peer-id-1 assumption)

Deliberately out of scope here (tracked as separate tasks):
- [COR-10](https://wanderingnerds.atlassian.net/browse/COR-10) — login/auth flow, assigning identity beyond the raw peer id
- [COR-11](https://wanderingnerds.atlassian.net/browse/COR-11) — `@rpc` conventions for gameplay calls
- [COR-12](https://wanderingnerds.atlassian.net/browse/COR-12) / [COR-13](https://wanderingnerds.atlassian.net/browse/COR-13) — MultiplayerSpawner/Synchronizer for actually replicating a player entity
- [COR-14](https://wanderingnerds.atlassian.net/browse/COR-14) — server-side validation baseline (this project trusts every connection for now)

## Known limitations (by design, for a foundation task)

- No dedicated/headless server mode wired up yet — `host_game()` always
  produces a listen server (host is also a player). Moving to `--headless`
  dedicated servers later doesn't require changing `network.gd`, just the
  scene that calls it.
- No authentication — anyone who can reach the port can join.
- `MAX_CLIENTS` (100) and `DEFAULT_PORT` (7000) are placeholders; revisit
  once real hosting infrastructure is decided (see the "Open Questions" on
  the Confluence research page).
