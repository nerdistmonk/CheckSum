#!/bin/bash
#
# CheckSum! The File Integrity Tabulator With The Right Stuff!
#
# NOTE: MD5 is great for checking against bitrot, but it is NOT SAFE for
# checking against intentional tampering, MD5 is not useful for encryption
# related purposes anymore, though it is possible to alter this script to use
# a different hash system. (Some options would be sha256sum, sha384sum,
# sha512sum and so on) 
#
# Script to create md5 hashes for files in and below the current directory
# or the directory passed at the commandline
# In the first run, create the sums for all files.
# In the second run,
#  - if the files have not changed, keep the entries
#  - if the files have been deleted, forget the entry
#  - if the files have changed, create new md5 hash.
#
# To use, run (name of program) (name of manifest)
# Make up a name if it's the first time use of the program.
#
# Version 1.0 / 05-09-23 - "Initial Release"
# Version 2.0 / 09-01-24 - "Major logic error fix release"
# Version 2.1 / 09-02-24 - "Minor Bug Fix Release"
# Version 2.5 / 09-03-24 - "Color Release"
# Version 2.6 / 09-04-24 - "Bait and Tackle Release"
# Version 2.6.1 / 09-04-24 - "Murphy's Release"
# Version 2.7.0 / 12-05-26 - "Maintenance Release"
#
# Developed by nerdistmonk from 2023-2024 / 2026 Bugfixes by Claude
# Original Concept by Ridgy of the askubuntu forums / 12-29-17
# Visit #yestertech on OFTC
#
# Released under General Public License 2.0
#
# Color Codes = 31 red, 32 = green, 33 = orange, 34 = blue, 36 = cyan
#

# Logic for instructions

if [ $# -lt 1 ] ; then
  echo -e "\e[34mUsage:\e[0m"
  echo "$0 <hashfile> [<topdir>]"
  echo
  exit
fi

# Here we set all of our global variables

export HASHFILE=$1
export PROG=$0
export TOPDIR='.'
if [ $# -eq 2 ] ; then TOPDIR=$2; fi

export BACKFILE="$HASHFILE".bck
export TMPFILE="$HASHFILE".tmp
export WRKFILE=1.tmp
export WRKFILE2=2.tmp
export WRKFILE3=3.tmp
export RESULTFILE=0results.txt

# Pulls the filename out of a manifest line and stores it in $filename.
# md5sum marks lines whose names contain a backslash or newline with a
# leading "\" and escapes the name, so we undo that here.

parse_entry() {
  local md5=${1%% *}
  filename=${1#* }
  filename=${filename:1}
  if [ "${md5:0:1}" == '\' ] ; then printf -v filename '%b' "$filename"; fi
}

# Our lists of filenames are kept one name per line. So that names containing
# a newline still fit on one line, they are escaped the same way md5sum does
# it: backslashes become \\, newlines \n and carriage returns \r.
# printf '%b' turns a stored name back into the real one.

escape_name() {
  esc=${1//\\/\\\\}
  esc=${esc//$'\n'/\\n}
  esc=${esc//$'\r'/\\r}
}

# Escapes a NUL-separated list of names from find -print0.

escape_list() {
  sed -z 's/\\/\\\\/g; s/\n/\\n/g; s/\r/\\r/g' | tr '\0' '\n'
}

# Lists the escaped names in a manifest. Lines starting with "\" are already
# escaped by md5sum; plain lines from older versions of this script may still
# hold a raw backslash or carriage return.

manifest_names() {
  sed -e '/^\\/!s/\\/\\\\/g' -e 's/^[^ ]* [ *]//' -e 's/\r/\\r/g' "$1"
}

# find's -wholename treats * ? [ ] and \ as wildcards. The manifest name is
# whatever the user picked, so these are escaped to make find match it
# exactly. The result is stored in $pat.

glob_escape() {
  local c i
  pat=
  for (( i=0; i<${#1}; i++ )) ; do
    c=${1:i:1}
    case "$c" in
      '*'|'?'|'['|']'|'\' ) pat+="\\$c";;
      * ) pat+=$c;;
    esac
  done
}

glob_escape "./$HASHFILE" ; export NOT_HASHFILE=$pat
glob_escape "./$BACKFILE" ; export NOT_BACKFILE=$pat
glob_escape "./$TMPFILE" ; export NOT_TMPFILE=$pat
glob_escape "$PROG" ; export NOT_PROG=$pat

# Asks user if they want to verify or update the checksum manifest

clear
echo -ne "\e[34mDo you want to verify manifest or update manifest? \e[0m"
read -p "(v/u) " vu

case $vu in 
	v ) echo -e "\e[33mVerifying Checksums...Stand By\e[0m";
		sed  $'s/\r//' "$HASHFILE" | md5sum -c - > "$RESULTFILE";
		sed -i '/: OK/d' "$RESULTFILE";
		exit 1;;
	u ) echo -e "\e[34mProceeding to Update...\e[0m";;
	* ) echo -e "\e[31minvalid response\e[0m";
		exit 1;;
esac

# In the first run, we create the file "$HASHFILE" if it does not exist
# You have to make sure that "$HASHFILE" does not contain any garbage for the first run!!

if [ ! \( -f "$HASHFILE" -a -s "$HASHFILE" \) ]; then
  echo -ne "\e[33mCreating "$HASHFILE" for the first time, Stand By\e[0m"
  find "$TOPDIR" ! -wholename "$NOT_HASHFILE" ! -wholename "$NOT_PROG" ! -wholename "$NOT_BACKFILE" ! -wholename "$NOT_TMPFILE" \
  ! -wholename "./$WRKFILE" ! -wholename "./$WRKFILE2" ! -wholename "./$WRKFILE3" ! -wholename "./$RESULTFILE" -type f -print0 | xargs -0 md5sum > "$HASHFILE"
  echo -e "\e[32mdone.\e[0m"
  exit
fi

# In the second run, we proceed to find the differences.
# First, find files with newer date than the hashfile
# We will also make a backup copy of the hash manifest.
# We also pre-create all working files so the logic can ignore
# them during operation.
#
# Alternate unused logic based on modification time of files
#find "$TOPDIR" -type f -newermm "$HASHFILE" -print > "$TMPFILE"

cp "$HASHFILE" "$BACKFILE"
touch "$TMPFILE"
touch "$WRKFILE"
touch "$WRKFILE2"
touch "$WRKFILE3"
find "$TOPDIR" ! -wholename "$NOT_HASHFILE" ! -wholename "$NOT_PROG" ! -wholename "$NOT_BACKFILE" ! -wholename "$NOT_TMPFILE" \
! -wholename "./$WRKFILE" ! -wholename "./$WRKFILE2" ! -wholename "./$WRKFILE3" ! -wholename "./$RESULTFILE" -type f -cnewer "$HASHFILE" -print0 | escape_list >> "$TMPFILE"
rm "$HASHFILE"

# Begin Processing of files with newer dates than manifest

echo -ne "\e[33mProcessing new or modified files, Stand By...\e[0m"
cat "$TMPFILE" | while IFS= read -r esc ; do
  printf -v filename '%b' "$esc"
  md5sum "$filename" >> "$HASHFILE"
done
echo -e "\e[32mdone.\e[0m"

# Now walk through the old file and process to new file
# The list of changed files is loaded into memory once, so checking each
# entry against it doesn't need a separate grep for every file.

declare -A changed
while IFS= read -r esc ; do
  [ -n "$esc" ] && changed[$esc]=1
done < "$TMPFILE"

cat "$BACKFILE" | while IFS= read -r line ; do
  parse_entry "$line"
  # Is it the manifest itself, the verify results, or one of our work files
  # left over from an interrupted update? None of these should be tracked.
  case "$filename" in
    "./$HASHFILE"|"./$BACKFILE"|"./$TMPFILE"|"./$WRKFILE"|"./$WRKFILE2"|"./$WRKFILE3"|"./$RESULTFILE" )
      printf '\e[36m%s has been removed!\e[0m\n' "$filename"
      continue;;
  esac
  # Does the file still exist?
  if [ -f "$filename" ] ; then
    # Has the file been modified?
    escape_name "$filename"
    if [ -n "${changed[$esc]+x}" ] ; then
      printf '\e[31m%s has changed!\e[0m\n' "$filename"
    else
      printf '%s\n' "$line" >> "$HASHFILE"
      #echo "$filename has not changed."
    fi
  else
    printf '\e[36m%s has been removed!\e[0m\n' "$filename"
  fi
done

# Generate a diff showing files not currently present in the manifest hashfile
# manifest_names is used to trim the hash from each line, presenting diff with a clean file of just filenames
# cat is used to then read the final workfile into md5sum which then appends the computed hashes
# and adds them to the hashfile.

echo -e "\e[33mRunning final scan for newly added files, Stand By.\e[0m"
find "$TOPDIR" ! -wholename "$NOT_HASHFILE" ! -wholename "$NOT_PROG" ! -wholename "$NOT_BACKFILE" ! -wholename "./$WRKFILE" \
! -wholename "./$WRKFILE2" ! -wholename "./$WRKFILE3" ! -wholename "$NOT_TMPFILE" ! -wholename "./$RESULTFILE" -type f -print0 | escape_list >> "$WRKFILE"
sort -o "$WRKFILE" "$WRKFILE"
manifest_names "$HASHFILE" > "$WRKFILE2"
sort -o "$WRKFILE2" "$WRKFILE2"
diff --old-line-format= \
--unchanged-line-format= \
--new-line-format=%L "$WRKFILE2" "$WRKFILE" > "$WRKFILE3"
sort -o "$WRKFILE3" "$WRKFILE3"
cat "$WRKFILE3" | while IFS= read -r esc ; do
  printf -v filename '%b' "$esc"
  md5sum "$filename" >> "$HASHFILE"
done

# We now may delete temporary files
rm "$BACKFILE"
rm "$TMPFILE"
rm "$WRKFILE"
rm "$WRKFILE2"
rm "$WRKFILE3"

exit
