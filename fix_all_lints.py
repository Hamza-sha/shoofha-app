import re
import os
from collections import defaultdict

def run_fix():
    log_path = "fix_analyze.txt"
    if not os.path.exists(log_path):
        log_path = "analyze.txt"
    if not os.path.exists(log_path):
        log_path = "analysis_output.txt"

    if not os.path.exists(log_path):
        print("Error: Could not find any analysis log file (fix_analyze.txt, analyze.txt, analysis_output.txt)")
        return

    print(f"Reading analysis log from: {log_path}")
    
    try:
        with open(log_path, "r", encoding="utf-16") as f:
            log_content = f.read()
    except UnicodeDecodeError:
        with open(log_path, "r", encoding="utf-8", errors="ignore") as f:
            log_content = f.read()

    pattern = re.compile(r'info - (.*?) - (lib[\\/].*?\.dart):(\d+):(\d+) - (\w+)')
    matches = pattern.findall(log_content)

    print(f"Found {len(matches)} issues in the log.")

    issues_by_file = defaultdict(list)
    for msg, filepath, line_str, col_str, rule in matches:
        issues_by_file[filepath].append({
            'line': int(line_str) - 1,
            'col': int(col_str) - 1,
            'rule': rule,
            'msg': msg
        })

    fixed_underscores = 0
    fixed_braces = 0

    for filepath, file_issues in issues_by_file.items():
        normalized_path = filepath.replace('\\', '/')
        if not os.path.exists(normalized_path):
            print(f"File not found: {normalized_path}")
            continue

        with open(normalized_path, "r", encoding="utf-8") as f:
            content = f.readlines()

        file_issues.sort(key=lambda x: (x['line'], x['col']), reverse=True)

        modified = False
        for issue in file_issues:
            line_idx = issue['line']
            col_idx = issue['col']
            rule = issue['rule']

            if line_idx >= len(content):
                print(f"[{normalized_path}] Line index {line_idx} out of range (max {len(content)})")
                continue

            line = content[line_idx]

            if rule == 'unnecessary_underscores':
                # Lenient check: if line contains multiple underscores anywhere
                # since line numbers or columns might have shifted slightly
                if "__" in line:
                    # Replace all __ or ___ with _
                    # Using a regex to find all occurrences of 2 or more underscores
                    new_line = re.sub(r'_{2,}', '_', line)
                    if new_line != line:
                        content[line_idx] = new_line
                        fixed_underscores += 1
                        modified = True
                else:
                    # Let's check nearby lines (+/- 3 lines) for shift resilience
                    found_shifted = False
                    for shift in [-3, -2, -1, 1, 2, 3]:
                        shifted_idx = line_idx + shift
                        if 0 <= shifted_idx < len(content):
                            shifted_line = content[shifted_idx]
                            if "__" in shifted_line:
                                new_line = re.sub(r'_{2,}', '_', shifted_line)
                                if new_line != shifted_line:
                                    content[shifted_idx] = new_line
                                    fixed_underscores += 1
                                    modified = True
                                    found_shifted = True
                                    break
                    if not found_shifted:
                        print(f"[{normalized_path}:{line_idx+1}] Could not find double underscores '__' on target or nearby lines.")

            elif rule == 'curly_braces_in_flow_control_structures':
                # Check target and nearby lines for single line if statements
                found_if = False
                for shift in [0, -1, -2, -3, 1, 2, 3]:
                    shifted_idx = line_idx + shift
                    if 0 <= shifted_idx < len(content):
                        shifted_line = content[shifted_idx]
                        trimmed = shifted_line.strip()
                        if trimmed.startswith('if') and not trimmed.endswith('{') and not trimmed.endswith('}'):
                            match_if = re.match(r'^(\s*if\s*\(.*?\))\s*(.*)$', shifted_line)
                            if match_if:
                                prefix = match_if.group(1)
                                statement = match_if.group(2).strip()
                                if statement.endswith(';') and not statement.startswith('{'):
                                    indent = shifted_line[:len(shifted_line) - len(shifted_line.lstrip())]
                                    new_line = f"{indent}{prefix} {{\n{indent}  {statement}\n{indent}}}\n"
                                    content[shifted_idx] = new_line
                                    fixed_braces += 1
                                    modified = True
                                    found_if = True
                                    break
                if not found_if:
                    print(f"[{normalized_path}:{line_idx+1}] Could not find single-line 'if' statement on target or nearby lines.")

        if modified:
            with open(normalized_path, "w", encoding="utf-8") as f:
                f.writelines(content)
            print(f"Fixed issues in: {normalized_path}")

    print("\n--- Summary ---")
    print(f"Fixed {fixed_underscores} unnecessary underscores.")
    print(f"Fixed {fixed_braces} curly braces.")

if __name__ == '__main__':
    run_fix()
