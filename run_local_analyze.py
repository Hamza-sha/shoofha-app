import subprocess
import os

def run():
    print("Running flutter analyze...")
    try:
        # Run flutter analyze and capture output
        result = subprocess.run(
            ["flutter", "analyze"],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            shell=True
        )
        
        # Write output to current_analyze.txt in UTF-8
        with open("current_analyze.txt", "w", encoding="utf-8") as f:
            f.write(result.stdout)
            if result.stderr:
                f.write("\nSTDERR:\n")
                f.write(result.stderr)
                
        print("Done! Analysis written to current_analyze.txt")
    except Exception as e:
        print(f"Error running flutter analyze: {e}")

if __name__ == '__main__':
    run()
