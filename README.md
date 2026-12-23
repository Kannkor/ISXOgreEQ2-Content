# Ogre zone files and fight files

These are the zone files and fight files that ship with Ogre for EverQuest II: the files under `default` in your
`Scripts\Ogre\EQ2\` folder. This repo matches the last Ogre release, plus any changes approved since then. When a release ships, the files here are
updated to match it.

| Folder here | Where it is on your PC | What it is |
|---|---|---|
| `IC/default/` | `Scripts\Ogre\EQ2\IC\default\` | Zone files: how the group runs through a zone |
| `IC/default/<Expansion>/scripts/` | the same folder there | Helper scripts a zone file starts, for you to read |
| `Encounters/default/` | `Scripts\Ogre\EQ2\Encounters\default\` | Fight files: what the group does in one named fight |
| `IC/ic.schema.json`, `Encounters/fight.schema.json` | the same paths | What a file may contain (JSON Schema) |

## Found a problem, or made something better?

- **You have a fix:** propose it as a change to the file. See [CONTRIBUTING.md](CONTRIBUTING.md). You only need a
  GitHub account and a web browser.
- **A fight is broken and you have no fix:** [open an issue](../../issues/new/choose) and say what goes wrong.

Every proposed change is checked automatically, then read by the Ogre team, and is then either taken in or turned
down. A change that is taken in reaches everyone with the next Ogre release. Nothing here is loaded into the game
straight from GitHub.

## Using a proposed change before it ships

A proposed change is a file you can read and copy. To try one, put it in your own folder (`Scripts\OgreSave\EQ2\IC\custom\`
or `Scripts\OgreSave\EQ2\Encounters\custom\`), never under `default`, where an update replaces it. **Read it first:**
a file can run commands on your characters. The checks flag a change that adds or changes one.

## The documentation

How these files work, step by step: [Zone files and fight files](https://kannkor.github.io/ISXOgre/EQ2/bot/developer/zone-files/).

## Terms

By proposing a change you agree that it may be changed, and that it ships with Ogre as part of these files. Nobody
is named or credited for a change, in a file, a release note or the documentation.
