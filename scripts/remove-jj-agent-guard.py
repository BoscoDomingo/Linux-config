"""One-time cleanup for installations made by the former agentGuards step."""

import json
import re
import shlex
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parents[1]
HELPER = HOME / '.local/bin/ai-agent-guard-jj-approval.py'


def managed(hook, provider):
    command = hook.get('command', '')
    if HELPER.name not in command:
        return False
    args = shlex.split(command)
    if args and Path(args[0]).name == 'python3':
        args = args[1:]
    return (len(args) >= 3 and args[0] in (str(HELPER), '$HOME/.local/bin/' + HELPER.name)
            and args[1:3] == ['--provider', provider]
            and args[3:] in ([], ['--event', 'bind'], ['--event', 'prompt']))


def remove_hooks(file, provider):
    path = HOME / file
    if not path.exists():
        return
    data = json.loads(path.read_text())
    events = data.get('hooks', {})
    original = json.dumps(events)
    for event, groups in list(events.items()):
        if not groups:
            continue
        for group in groups.copy():
            if 'hooks' in group:
                hooks = group['hooks']
                kept = [h for h in hooks if not managed(h, provider)]
                if hooks and not kept:
                    groups.remove(group)
                else:
                    group['hooks'] = kept
            elif managed(group, provider):
                groups.remove(group)
        if not groups:
            del events[event]
    if HELPER.name in json.dumps(events):
        raise ValueError(f'Review unrecognized guard commands in {path} before unlinking')
    if json.dumps(events) != original:
        path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')


for file, provider in [('.cursor/hooks.json', 'cursor'), ('.claude/settings.json', 'claude'),
                       ('.codex/hooks.json', 'codex')]:
    remove_hooks(file, provider)

for file in ('.claude/CLAUDE.md', '.codex/AGENTS.md'):
    path = HOME / file
    if path.exists():
        text = path.read_text()
        clean = re.sub(r'^<!-- dotfiles:jujutsu-ai-approval -->\n.*?^<!-- /dotfiles:jujutsu-ai-approval -->\n?',
                       '', text, flags=re.M | re.S)
        if clean != text:
            path.write_text(clean)

for link, source in [(HELPER, 'AI/agent-guards/jj-approval.py'),
                     (HOME / '.cursor/rules/jj-ai-approval.mdc', 'AI/.cursor/rules/jj-ai-approval.mdc')]:
    if link.is_symlink() and link.resolve() == REPO / source:
        link.unlink()
