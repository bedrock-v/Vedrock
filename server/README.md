## Commands

Set `Config.operator_uuids` to the UUIDs of trusted Xbox accounts. Only
authenticated operators can change or query world settings. The server
accepts `time set|add|query`, `weather clear|rain|thunder [seconds]`,
`weather query` and `gamerule [name] [value]`. Use `help` to list commands.
Use `gamerule` to list the available rules. The server checks daylight,
weather, mob spawning, mob loot, fire ticks and fire damage. Some other
rules are only stored and advertised to clients.

## Remote console

`Server.console` runs trusted commands, including `list` for online players.
RCON is disabled by default. Set `Config.rcon` to an `rcon.Config` with a TCP
address and a nonempty password to enable it. Authenticated clients have
console privileges. Use a loopback address such as `127.0.0.1:25575` and
a private tunnel for remote access. RCON sends passwords in plain text.

The executable reads optional settings from `vedrock.toml` in the working
directory. Omit either listener section to leave that service disabled.
Choose a private password before enabling RCON. Query uses UDP.

```toml
[rcon]
address = "127.0.0.1:25575"
password = ""

[query]
address = "127.0.0.1:19133"

[world]
metadata_path = "worlds/metadata.json"

[player]
progress_directory = "players/progress"
```

## Items and containers

Operators can use `give player item [count]` and `setblock x y z block` in
loaded chunks. The server reads item IDs from the bundled item palette.
Inventory transfers support taking, placing and swapping plain stacks.
The creative catalogue includes plain entries from the bundled list.
Items with custom NBT or nonzero metadata are omitted.
Furnaces, smokers and blast furnaces consume fuel while loaded and award
experience on collection. Container contents and inventories live in memory.

Ender chests share one inventory per session. Enchanting tables offer
three choices based on the item, player seed and nearby bookshelves.
Survival players spend levels and lapis. Creative players pay neither.

Adjacent matching chests share 54 slots. Breaking one leaves the other
half intact. In creative mode a filled shulker box returns to the inventory
with its contents. Placing it consumes that box. Boxes cannot be nested.

## Scoreboards

Use `scoreboard objectives` to add, remove, list or display dummy objectives.
`scoreboard players` accepts set, add, remove and reset. The display slots
are sidebar, list and belowname. Manage membership and team options through
`scoreboard teams`. Each world keeps its own scoreboard.

## Mining

Players can use `/craft crafting_table`, `/craft wooden_pickaxe`,
`/craft stone_pickaxe` and `/craft iron_pickaxe`. The command consumes
four planks for a table or three matching materials and two sticks for
a pickaxe. It records progress after the item enters the inventory.

Survival mining uses the time since the player started breaking the
block. Registered building blocks and ores check the pickaxe tier before
dropping items. Silk Touch preserves the block and suppresses ore experience.

## Movement

Movement consumes separate horizontal and vertical allowances. Elapsed
time restores at most one second of credit. The server sends a position
correction when a move exceeds either allowance. Spectators are exempt.

## Entities

Use `summon entity x y z` in a loaded chunk. The world spawns animals
and monsters around players with separate population limits. Wolves can
follow a player after receiving a bone. Feeding nearby cows, sheep, pigs
or chickens lets them breed. Interacting with a trader exchanges the
held payment for the first matching offer the player can afford.

Interact with a boat or minecart to ride it. Forward input steers the
vehicle. Minecarts require rails. Mob deaths can grant loot, experience
and advancement notifications. Set `Config.progress_directory` to save
advancement progress for Xbox authenticated players on disconnect.
Other players keep progress only during their session.

Hostile mobs can hurt survival and adventure players. Equipped armor
reduces damage and loses durability. Lethal damage returns the player
to spawn with full health. Unless keepinventory is enabled, players drop
their items and up to 100 experience points. Uncollected drops expire
after 6000 ticks.

Thunderstorms can strike exposed ground near players. Lightning damages
nearby creatures, turns pigs into zombie pigmen and villagers into witches,
and can start fires when fire ticks are enabled.
