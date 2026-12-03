#!/usr/bin/env python3
"""Fail when app code builds a monospaced system font anywhere but a shared constant.

On macOS 26, creating a new monospaced system font on every draw, with no long-lived copy, makes
CoreText throw after about 50 to 100 creations ("attempt to insert nil object"). Velinshot crashed
that way while a window with a shortcut keycap resized. Drawing code must use StudioFonts instead.
An in-app check cannot catch this reliably: any earlier long-lived copy in the process hides it.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
CALL = re.compile(r'\bmonospacedSystemFont\s*\(')
SHARED = re.compile(r'^\s*static\s+let\s+\w+\s*=\s*NSFont\.monospacedSystemFont\(')

def main() -> int:
    problems = []
    for path in sorted((ROOT / 'Sources').rglob('*.swift')):
        if path.name.endswith('Checks.swift'):
            continue
        for number, line in enumerate(path.read_text().splitlines(), 1):
            if CALL.search(line) and not SHARED.match(line):
                problems.append(f'{path.relative_to(ROOT)}:{number}: {line.strip()[:120]}')
    if problems:
        print('Monospaced system fonts must come from a shared static constant such as StudioFonts:')
        print('\n'.join(problems))
        return 1
    print('Font reuse check passed: monospaced system fonts are shared constants.')
    return 0

if __name__ == '__main__':
    sys.exit(main())
