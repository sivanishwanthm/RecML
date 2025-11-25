#!/bin/bash

# Clear the previous report
rm -f brokenlist.md

# --- External Link Checking ---
echo "Checking for broken external links..."

# Find all unique external URLs, excluding this script and its output
git ls-files | xargs -I{} grep -E -o "https?://[a-zA-Z0-9./?=&+*:%#@_~-]*" {} | grep -v "find_broken_links.sh" | grep -v "brokenlist.md" | sed 's/[.,!?;:]*$//' | sort -u > unique_urls.txt

# Check each unique URL
while read -r url; do
  # Get the server response, following redirects
  response=$(wget --spider --server-response --timeout=10 --tries=2 "$url" 2>&1)

  # Check the exit status of wget
  if [ $? -ne 0 ]; then
    # Extract the final HTTP status from the response
    http_status_line=$(echo "$response" | grep "  HTTP/" | tail -n1)
    http_status=$(echo "$http_status_line" | awk '{print $2, $3, $4}')

    # Determine the error type
    if [[ -z "$http_status" ]]; then
        error_type="Connection Timeout or Network Failure"
    elif [[ "$http_status" == "404 Not Found" ]]; then
      error_type="404 Not Found"
    else
      error_type="Server Error: $http_status"
    fi

    # Append to the report
    echo "Broken URL: $url" >> brokenlist.md
    echo "Error Type: $error_type" >> brokenlist.md

    files_with_broken_link=$(git grep -lF "$url" | grep -v "brokenlist.md" | grep -v "find_broken_links.sh")
    if [ -n "$files_with_broken_link" ]; then
        echo "Found in files:" >> brokenlist.md
        echo "$files_with_broken_link" | while read -r file; do
            echo "- $file" >> brokenlist.md
        done
    fi
    echo "" >> brokenlist.md
  fi
done < unique_urls.txt

rm -f unique_urls.txt

# --- Internal Link Checking ---
echo "Checking for broken internal links..."

# Find all files with markdown-style links, excluding this script and its output
git ls-files | xargs grep -l -E '\[.*\]\((.*)\)' | grep -v "find_broken_links.sh" | grep -v "brokenlist.md" | while read -r file; do
  # Extract links from the file
  grep -E -o '\[.*\]\(([^)]+)\)' "$file" | while read -r line; do
    # Get the link part, handling links with titles like `(path/to/file.md "title")`
    link=$(echo "$line" | sed -n 's/.*(\(.*\)).*/\1/p' | awk '{print $1}')

    # Skip external links and anchor links
    if [[ "$link" == http* || "$link" == \#* ]]; then
      continue
    fi

    # Handle root-relative vs file-relative paths
    if [[ "$link" == /* ]]; then
      # It's a root-relative link, check from the repo root
      target_path="${link:1}"
    else
      # It's a file-relative link, resolve from the file's directory
      dir=$(dirname "$file")
      target_path="$dir/$link"
    fi

    # Check if the linked file or directory exists
    if [ ! -e "$target_path" ]; then
      echo "Broken Internal Link: $link" >> brokenlist.md
      echo "Error Type: File Not Found" >> brokenlist.md
      echo "Found in file: $file" >> brokenlist.md
      echo "" >> brokenlist.md
    fi
  done
done

if [ ! -f "brokenlist.md" ]; then
  echo "No broken links found."
else
  echo "Link check complete. See brokenlist.md for results."
fi
