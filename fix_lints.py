import re
import os

with open("fix_analyze.txt", "r", encoding="utf-16") as f:
    lines = f.readlines()

issues = []
for line in lines:
    if "unnecessary_underscores" in line:
        parts = line.strip().split(" - ")
        if len(parts) >= 3:
            file_info = parts[2]
            path_parts = file_info.split(":")
            if len(path_parts) == 3:
                file_path = path_parts[0].strip()
                line_num = int(path_parts[1]) - 1 # 0-indexed
                col_num = int(path_parts[2]) - 1
                issues.append((file_path, line_num, col_num))

from collections import defaultdict
file_issues = defaultdict(list)
for filepath, line, col in issues:
    file_issues[filepath].append((line, col))

count = 0
for filepath, locs in file_issues.items():
    if not os.path.exists(filepath): continue
    with open(filepath, "r", encoding="utf-8") as f:
        content = f.readlines()
    
    # Sort locs by line, then column descending to avoid offset issues
    locs.sort(key=lambda x: (x[0], -x[1]))
    
    for line_idx, col_idx in locs:
        line = content[line_idx]
        start = col_idx
        end = start
        while end < len(line) and line[end] == '_':
            end += 1
        
        if end > start + 1:
            content[line_idx] = line[:start] + '_' + line[end:]
            count += 1
            
    with open(filepath, "w", encoding="utf-8") as f:
        f.writelines(content)
        
print(f"Fixed {count} unnecessary underscores")
