"""The check every proposed change gets (run by .github/workflows/check.yml).

    python check_pr.py <repo> [<base> <head>]      base and head default to HEAD^1 and HEAD (a pull request's merge commit)

What it checks, for every file the change adds, changes or removes:
  - the path: only .json files under IC/default/ and Encounters/default/ may change, as plain files, with names every
    PC can hold: no name that differs from another file or folder only by letter case, no Windows device name (CON, AUX,
    NUL, COM1 ...), none of <>:"|?* or a backslash or a control character, no name or folder ending in a dot or a space, at most
    MAX_PATH_LEN characters;
  - the size: at most MAX_BYTES;
  - the text: UTF-8, valid JSON, no key given twice in one object, no path from someone's PC in a key or a value;
  - the schema: the file fits IC/ic.schema.json or Encounters/fight.schema.json, AS THE BASE BRANCH HAS IT, with a stock
    validator (Draft 2020-12);
  - commands: a step that runs a command or a script, or a LavishScript[...] value, that the change adds or alters is
    listed and flagged. Flagged is not failed: such a change needs a team member to read every line of it.

Known limit: a stock validator ignores the schemas' own word lists (x-words), so it cannot catch every word a step does
not understand. The game's own checks are run on every change before it is taken in.

Exit 0 = passed (flagged or not), 1 = failed, 2 = the check could not run.
"""
import collections
import json
import os
import re
import subprocess
import sys

MAX_BYTES = 1024 * 1024
MAX_PATH_LEN = 180     # the longest shipped path is 132; the install folder comes in front of it on a user's PC
RESERVED = re.compile(r"^(con|prn|aux|nul|com[0-9\u00b9\u00b2\u00b3]|lpt[0-9\u00b9\u00b2\u00b3]|conin\$|conout\$)(\..*)?$", re.IGNORECASE)
BAD_CHARS = re.compile(r'[<>:"|?*\\\x00-\x1f\x7f]')
TREES = {"IC/default/": "IC/ic.schema.json", "Encounters/default/": "Encounters/fight.schema.json"}
COMMAND_STEPS = {"raw", "gameCommand", "runscript", "script", "method"}
LAVISH = "lavishscript["   # matched in ANY letter case, as the engine reads it
PC_PATH = re.compile(r"(?<![A-Za-z])[A-Za-z]:[\\/]|^\\\\[^\\]+\\|/(?:home|Users)/[^/\s]+/")  # on decoded strings: a drive letter, a network share, a home folder


def unsafe_name(path):
    """-> why a path is one a user's PC cannot hold (Windows rules: every user is on Windows), or None"""
    if len(path) > MAX_PATH_LEN:
        return "the path is %d characters long - at most %d" % (len(path), MAX_PATH_LEN)
    for part in path.split("/"):
        if not part:
            return "an empty folder name"
        bad = BAD_CHARS.search(part)
        if bad:
            return "%s holds %s, which a Windows file name cannot" % (json.dumps(part), json.dumps(bad.group(0)))
        if RESERVED.match(part):
            return "%s is a Windows device name - no file or folder can be called that" % json.dumps(part)
        if part != part.rstrip(". "):
            return "%s ends in a dot or a space, which Windows drops" % json.dumps(part)
    return None


def case_clashes(paths, changed):
    """-> {changed path: the other spelling} for a changed path that equals another file or folder of the tree when
    letter case is ignored (Windows sees one name: the second overwrites the first)"""
    seen = collections.defaultdict(set)
    for p in paths:
        parts = p.split("/")
        for i in range(1, len(parts) + 1):
            pre = "/".join(parts[:i])
            seen[pre.lower()].add(pre)
    out = {}
    for p in changed:
        parts = p.split("/")
        for i in range(1, len(parts) + 1):
            pre = "/".join(parts[:i])
            other = sorted(seen[pre.lower()] - {pre})
            if other:
                out[p] = other[0]
                break
    return out


def git(repo, *argv, binary=False):
    r = subprocess.run(["git", "-C", repo, *argv], capture_output=True)
    if r.returncode != 0:
        raise RuntimeError("git " + " ".join(argv) + ": " + r.stderr.decode("utf-8", "replace").strip())
    return r.stdout if binary else r.stdout.decode("utf-8")


def changed_files(repo, base, head):
    """[(status, path, new mode)] - renames are a remove plus an add, so both sides are checked"""
    out = git(repo, "diff", "--raw", "-z", "--no-renames", "--no-abbrev", base, head)
    parts = [p for p in out.split("\0") if p]
    files = []
    for i in range(0, len(parts), 2):
        meta = parts[i].split()       # ":<old mode> <new mode> <old sha> <new sha> <status>"
        files.append((meta[4], parts[i + 1], meta[1]))
    return files


def show(repo, rev, path):
    """a file's bytes at a commit (cat-file: `git show` first asks Windows whether the argument is a file, and a long
    one fails with "Filename too long")"""
    return git(repo, "cat-file", "-p", rev + ":" + path, binary=True)


class DuplicateKey(ValueError):
    pass


def no_duplicates(pairs):
    seen = set()
    for k, _ in pairs:
        if k in seen:
            raise DuplicateKey(k)
        seen.add(k)
    return dict(pairs)


def parse(raw):
    """-> (data, None) or (None, why)"""
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as e:
        return None, "not UTF-8 text (byte %d)" % e.start
    if text.startswith("﻿"):
        text = text[1:]
    try:
        return json.loads(text, object_pairs_hook=no_duplicates), None
    except DuplicateKey as e:
        return None, "the key %s is given twice in one object" % json.dumps(str(e))
    except json.JSONDecodeError as e:
        return None, "not valid JSON: %s (line %d, column %d)" % (e.msg, e.lineno, e.colno)


def command_items(data, path=""):
    """every piece of a file that runs something: [(where, canonical json)]"""
    out = []
    if isinstance(data, dict):
        if isinstance(data.get("do"), str) and data["do"] in COMMAND_STEPS:
            out.append((path or "/", "step " + json.dumps(data, sort_keys=True, ensure_ascii=False)))
        for k, v in data.items():
            p = path + "/" + str(k)
            if path == "" and k == "run" and isinstance(v, dict) and "iss" in v:
                out.append((p, "run " + json.dumps(v, sort_keys=True, ensure_ascii=False)))
            if path == "/initialize" and k == "scripts":
                out.append((p, "scripts " + json.dumps(v, sort_keys=True, ensure_ascii=False)))
            out.extend(command_items(v, p))
    elif isinstance(data, list):
        for i, v in enumerate(data):
            out.extend(command_items(v, path + "/" + str(i)))
    elif isinstance(data, str) and LAVISH in data.lower():
        out.append((path, "value " + json.dumps(data, ensure_ascii=False)))
    return out


def strings(data, path=""):
    """every key and string value, decoded: [(where, text)]"""
    out = []
    if isinstance(data, dict):
        for k, v in data.items():
            out.append((path + "/" + str(k), str(k)))
            out.extend(strings(v, path + "/" + str(k)))
    elif isinstance(data, list):
        for i, v in enumerate(data):
            out.extend(strings(v, path + "/" + str(i)))
    elif isinstance(data, str):
        out.append((path or "/", data))
    return out


def new_commands(old, new):
    """the command pieces of `new` that `old` does not have (a multiset difference: a copy of one counts)"""
    have = collections.Counter(c for _, c in command_items(old)) if old is not None else collections.Counter()
    out = []
    for where, c in command_items(new):
        if have[c] > 0:
            have[c] -= 1
        else:
            out.append((where, c))
    return out


def tree_of(path):
    for t in TREES:
        if path.startswith(t):
            return t
    return None


def check(repo, base, head):
    from jsonschema import Draft202012Validator  # imported here so --help works without it

    errors, warnings, flagged, ok = [], [], [], []
    validators = {}

    def validator(tree):
        if tree not in validators:
            schema = json.loads(show(repo, base, TREES[tree]))
            Draft202012Validator.check_schema(schema)
            validators[tree] = Draft202012Validator(schema)
        return validators[tree]

    files = changed_files(repo, base, head)
    if not files:
        errors.append(("", "the change has no files"))
    tree_paths = [p for p in git(repo, "ls-tree", "-r", "-z", "--name-only", head).split("\0") if p]
    clashes = case_clashes(tree_paths, [p for s, p, _ in files if s != "D"])
    for status, path, mode in files:
        tree = tree_of(path)
        if tree is None or not path.endswith(".json"):
            errors.append((path, "only .json files under IC/default/ and Encounters/default/ may change here"))
            continue
        if status == "D":
            warnings.append((path, "this change removes a file that ships with Ogre"))
            continue
        why = unsafe_name(path)
        if why:
            errors.append((path, why))
            continue
        if path in clashes:
            errors.append((path, "differs from %s only by letter case - on Windows they are the same file" % json.dumps(clashes[path])))
            continue
        if mode != "100644":
            errors.append((path, "not a plain file (git mode %s) - only plain .json files may change" % mode))
            continue
        raw = show(repo, head, path)
        if len(raw) > MAX_BYTES:
            errors.append((path, "%d bytes - a file may be at most %d" % (len(raw), MAX_BYTES)))
            continue
        data, why = parse(raw)
        if why:
            errors.append((path, why))
            continue
        for where, s in strings(data):
            if PC_PATH.search(s):
                errors.append((path, "a path from someone's PC at %s - leave it out" % where))
        bad = sorted(validator(tree).iter_errors(data), key=lambda e: list(e.absolute_path))
        for e in bad[:20]:
            where = "/" + "/".join(str(p) for p in e.absolute_path)
            errors.append((path, "does not fit the schema at %s: %s" % (where, e.message[:300])))
        if len(bad) > 20:
            errors.append((path, "... and %d more schema errors" % (len(bad) - 20)))
        old = None
        if status != "A":
            old_data, _ = parse(show(repo, base, path))
            old = old_data
        for where, c in new_commands(old, data):
            flagged.append((path, where, c))
        if not bad:
            ok.append(path)
    return files, errors, warnings, flagged, ok


def report(files, errors, warnings, flagged, ok):
    gh = os.environ.get("GITHUB_ACTIONS") == "true"
    lines = ["## The check", ""]
    lines.append("**%s** - %d file(s) changed, %d fit the schema." % ("FAILED" if errors else "PASSED", len(files), len(ok)))
    lines.append("")
    lines.append("**Runs commands: %s**" % ("YES - a team member must read every line before it is taken in" if flagged else "no"))
    lines.append("")
    if errors:
        lines += ["### Problems", ""] + ["- `%s`: %s" % (p, w) for p, w in errors] + [""]
    if warnings:
        lines += ["### Notes", ""] + ["- `%s`: %s" % (p, w) for p, w in warnings] + [""]
    if flagged:
        lines += ["### Steps and values that run something, added or changed", ""]
        for p, where, c in flagged:
            lines.append("- `%s` at `%s`: `%s`" % (p, where, c[:400].replace("`", "'")))
        lines.append("")
    lines += ["A stock validator does not know every word a step understands; the game's own checks run before a change is taken in.", ""]
    text = "\n".join(lines)
    print(text)
    if gh:
        for p, w in errors:
            print("::error file=%s::%s" % (p.split(":")[0], w.replace("\n", " ")))
        for p, w in warnings:
            print("::warning file=%s::%s" % (p, w))
        if flagged:
            print("::warning::This change adds or alters steps that run commands or scripts - see the summary")
        summary = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary:
            with open(summary, "a", encoding="utf-8") as f:
                f.write(text + "\n")


def main(argv):
    if len(argv) not in (2, 4) or argv[1] in ("-h", "--help"):
        print(__doc__)
        return 2
    repo = argv[1]
    base, head = (argv[2], argv[3]) if len(argv) == 4 else ("HEAD^1", "HEAD")
    try:
        result = check(repo, base, head)
    except Exception as e:  # the check could not run - never a silent pass
        print("the check could not run: %s" % e)
        return 2
    report(*result)
    return 1 if result[1] else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
