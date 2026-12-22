"""Sync portable T3 preferences without copying the userdata directory."""

import argparse
import json
import platform
import sys
import time
from pathlib import Path
from tempfile import NamedTemporaryFile

SHARED = Path(__file__).resolve().parent
WSL = "microsoft" in platform.release().lower()


def read(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError(f"Unexpected T3 settings format: {path}")
    return data


def write(path, data):
    if path.exists() and read(path) == data:
        return
    if path.is_symlink():
        raise ValueError(f"Refusing to replace symlink: {path}")
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as f:
        temp = Path(f.name)
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    try:
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)
    print(f"Updated {path}")


def merge(local, tracked):
    if not isinstance(local, dict) or not isinstance(tracked, dict):
        return tracked
    return local | {k: merge(local.get(k), v) for k, v in tracked.items()}


def fields(names):
    return dict.fromkeys(names.split())


# T3 removes server settings set back to defaults. Keep a stable allowlist so
# a reset can remove a key from Git and the next edit can add it again.
SERVER = fields("idleCompaction backgroundCompactionEnabled autoResumeLimitedThreads "
                "sidebarAutoSettleKeepPullRequests snoozeLimitedThreads")
SERVER["storageCleanup"] = fields("worktreeOnMerge browserArtifactsAfterDays logsAfterDays")
PROVIDERS = ("acpRegistry_github_copilot", "opencode", "claudeAgent", "codex")
MODELS = {
    name: {**fields("instanceId model"), "options": [fields("id value")]}
    for name in ("defaultModelSelection", "fallbackModelSelection", "textGenerationModelSelection")
}
MODELS["favorites"] = [fields("provider model")]
MODELS["providerInstances"] = {
    name: fields("driver enabled displayName accentColor usageAccess") for name in PROVIDERS
}
MODELS["providerInstances"]["acpRegistry_github_copilot"]["config"] = fields(
    "agentId distribution registryIconUrl"
)
MODELS["providerModelPreferences"] = {
    name: {"hiddenModels": [], "modelOrder": []} for name in PROVIDERS
}


def project(template, live):
    result = {}
    for key, value in template.items():
        if key not in live:
            continue
        new = live[key]
        if isinstance(value, dict) and isinstance(new, dict):
            result[key] = project(value, new)
        elif isinstance(value, list) and isinstance(new, list):
            if value and isinstance(value[0], dict):
                result[key] = [project(value[0], item) for item in new if isinstance(item, dict)]
            elif all(isinstance(item, str) for item in new):
                result[key] = new
        elif not isinstance(new, (dict, list)) and not isinstance(value, (dict, list)):
            result[key] = new
    return result


def update(tracked, previous, current):
    # Apply only this backend's edits, never its stale copy of the other backend's settings.
    result = tracked.copy()
    for key in previous.keys() - current.keys():
        # Restoring defaults must not delete untracked provider fields.
        if isinstance(previous[key], dict) and isinstance(result.get(key), dict):
            remaining = update(result[key], previous[key], {})
            if remaining:
                result[key] = remaining
                continue
        result.pop(key, None)
    for key, value in current.items():
        if key in previous and previous[key] == value:
            continue
        if isinstance(value, dict):
            result[key] = update(result.get(key, {}), previous.get(key, {}), value)
        else:
            result[key] = value
    return result


def files(windows_home):
    repo = windows_home / 'Windows-config/T3 Code/settings' if windows_home else SHARED
    userdata = (windows_home or Path.home()) / '.t3/userdata'
    yield repo / 'settings.json', userdata / 'settings.json'
    if windows_home or not WSL:
        yield repo / 'client-settings.json', userdata / 'client-settings.json'
    if windows_home:
        yield repo / 'desktop-settings.json', userdata / 'desktop-settings.json'


def schemas(source):
    if source.name == 'settings.json':
        schema = SERVER.copy()
        if source.parent != SHARED:
            schema['providerInstances'] = {
                'acpRegistry_github_copilot': {'config': fields('commandPath')}
            }
        yield source, schema
        yield SHARED / 'models.json', MODELS
    elif source.name == 'desktop-settings.json':
        yield source, fields('wslBackendEnabled')
    else:
        yield source, read(source)


def track(source, target, state):
    live = read(target)
    for path, schema in schemas(source):
        snapshot = state / path.name
        current = project(schema, live)
        if snapshot.exists():
            write(path, update(read(path), read(snapshot), current))
        write(snapshot, current)


def watch(windows_home):
    # DrvFS doesn't deliver inotify events for changes made by Windows apps.
    stamps = {}
    while True:
        for profile in [None] + ([windows_home] if windows_home else []):
            state = Path.home() / '.local/state/t3-dotfiles' / ('windows' if profile else 'linux')
            for source, target in files(profile):
                try:
                    stat = target.stat()
                    stamp = (stat.st_ino, stat.st_mtime_ns, stat.st_size)
                    if stamps.get(target) != stamp and source.exists():
                        track(source, target, state)
                        stamps[target] = stamp
                except FileNotFoundError:
                    continue
                except (OSError, ValueError, KeyError, TypeError) as error:
                    print(f'Cannot sync {target}: {type(error).__name__}', file=sys.stderr)
        time.sleep(1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["seed", "apply", "watch"])
    parser.add_argument("--windows-home", type=Path, help="Windows profile mounted in WSL")
    args = parser.parse_args()
    if args.action == "watch":
        return watch(args.windows_home if WSL else None)

    for source, target in files(args.windows_home):
        if args.action == "seed" and target.exists():
            continue
        local = read(target) if target.exists() else {}
        tracked = {}
        previous = {}
        for path, schema in schemas(source):
            tracked = merge(tracked, read(path))
            previous = merge(previous, project(schema, local))
        write(target, update(local, previous, tracked))


if __name__ == "__main__":
    main()
