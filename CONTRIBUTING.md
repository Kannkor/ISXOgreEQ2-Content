# Proposing a change

You need a GitHub account and a web browser. You do not need git.

## 1. Get it working in the game first

Make your change in your own folder and run it, so you know it works:

- **A fight file:** copy the shipped file into `Scripts\OgreSave\EQ2\Encounters\custom\` at the same place
  (`custom\<Expansion>\<Zone>\<Named>.json`), change it, and type `ogre encounter reload`.
- **A zone file:** copy it into `Scripts\OgreSave\EQ2\IC\custom\`, change it, and press **Reload** in the IC window.
  If it starts helper scripts (`initialize.scripts`), copy the `scripts` folder beside it too.

The Content Builder window, and the line each reload prints, tell you if the file has a problem. See
[Check your file](https://kannkor.github.io/ISXOgre/EQ2/bot/developer/zone-files/checking/).

## 2. Turn your file into a change to the shipped file

The change you propose is a change to the file in this repo, at the same path as the shipped one.

- **Your file is a whole copy:** paste your version over the file here.
- **Your fight file holds only the part you changed** (the bot lays a custom fight file over the shipped one key by
  key): put each key you wrote into the shipped file in its place. A key you gave replaces the shipped one whole,
  so a list you changed is your whole list. If your file has `"noMerge": true`, it replaced the shipped file
  completely: paste it whole, and leave out `noMerge`.

Change the parts you mean to change and nothing else. Keep the file's layout, so the change is easy to read.

## 3. Propose it from the web page

1. Open the file in this repo and click the pencil (**Edit this file**). GitHub makes your own copy of the repo
   (a fork) for you.
2. Make your change.
3. Click **Commit changes...**, then **Propose changes**, then **Create pull request**.
4. Fill in the form that opens: what was wrong, what you changed, and how you tested it.

**A new fight** that has no file yet: in the right folder, click **Add file**, then **Create new file**.

## What to say about your testing

Say enough that someone who was not there can trust the change:

- **What was wrong before:** what the group did, and what happened.
- **What you changed,** in plain words.
- **How you tested it:** how many kills with your change, the zone's difficulty, the group or raid you ran it with
  (classes are enough), and anything that went wrong.

A change to where people stand needs at least one kill. A change to what the group does in the fight needs a few.

## Keep to these

- **One fight or one zone per change.** Two fixes are two changes.
- **Only the `.json` files under `IC/default/` and `Encounters/default/`.** The schemas, this page and the repo's
  other files are kept by the Ogre team; a change to them is turned down. The same goes for the helper scripts
  (`.iss`) a zone file starts: open an issue and say what the script gets wrong.
- **Nothing personal in a file:** no character names, account names, or paths from your PC.
- **Notes for other players start `_public_`:** `_public_comment`, `_public_why` and so on. The bot never reads
  them. Any other key starting `_` is not taken in. In a helper script, the same goes for a comment: `; public: <text>`.
- **Steps that run commands get extra reading.** A change that adds or changes a step that runs a command or a
  script (`raw`, `gameCommand`, `runscript`, `script`, `method`, a zone file's `run`, a fight file's
  `initialize.scripts`) or a `LavishScript[...]` value is flagged. It is taken in only after an Ogre team member
  has read every line of it. If plain steps can do the job, use them.

## What happens next

1. **The check runs.** It makes sure every file you changed is valid JSON, fits the schema, and is in the right
   place. The first time you propose a change, the check waits until a team member lets it run.
2. **A team member reads it.** Your change is then taken in, sent back with questions, or turned down. It can be
   taken in with changes of our own.
3. **It ships with the next Ogre release.** After that release this repo matches it again.

The check cannot test a file the way the game does: it does not know every word a step understands. The team runs
the game's own checks on every change before it is taken in.

## Terms

By proposing a change you agree that it may be changed, and that it ships with Ogre as part of these files. Nobody
is named or credited for a change, in a file, a release note or the documentation.
