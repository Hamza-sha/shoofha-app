import os
import re
import json

directories = [
    'lib/features/auth',
    'lib/features/main_shell',
    'lib/features/feed',
    'lib/features/commerce',
    'lib/features/merchant',
    'lib/features/profile',
    'lib/features/settings',
    'lib/features/support',
    'lib/core/auth',
    'lib/core/widgets'
]

found_strings = set()
files_with_strings = {}

for d in directories:
    if not os.path.exists(d): continue
    for root, dirs, files in os.walk(d):
        for file in files:
            if file.endswith('.dart'):
                filepath = os.path.join(root, file)
                with open(filepath, 'r', encoding='utf-8') as f:
                    content = f.read()
                    strings = re.findall(r"'([^']*[\u0600-\u06FF][^']*)'", content)
                    strings += re.findall(r'"([^"]*[\u0600-\u06FF][^"]*)"', content)
                    for s in strings:
                        if '$' not in s:
                            found_strings.add(s)
                            if filepath not in files_with_strings:
                                files_with_strings[filepath] = []
                            files_with_strings[filepath].append(s)

with open('arabic_strings.json', 'w', encoding='utf-8') as f:
    json.dump(files_with_strings, f, ensure_ascii=False, indent=2)
print('Done!')
