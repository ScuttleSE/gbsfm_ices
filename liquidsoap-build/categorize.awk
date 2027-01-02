# Usage: awk -f categorize.awk extension-categories.txt all-extensions.txt
# Writes JSON (categories in file order, then "Other") to stdout, the flat list to
# FLAT (set with -v FLAT=path), and warnings about uncategorized extensions to stderr.
FNR == NR {
  sub(/#.*/, "")
  if (match($0, /^[ \t]*\[[^]]+\]/)) {
    cat = $0; sub(/^[ \t]*\[/, "", cat); sub(/\].*/, "", cat)
    if (cat != "exclude" && !(cat in seen)) { seen[cat] = 1; order[++n] = cat }
    next
  }
  for (i = 1; i <= NF; i++) if (!($i in catof)) catof[$i] = cat
  next
}
$0 != "" {
  e = $0
  c = (e in catof) ? catof[e] : "Other"
  if (c == "exclude") next
  if (c == "Other") { other = other " " e; if (!("Other" in seen)) { seen["Other"] = 1; order[++n] = "Other" } }
  # plain if/else with a counter: mawk (Debian's awk) mishandles the "(c in list) ? ..." form
  if (count[c]++) list[c] = list[c] ", \"" e "\""
  else list[c] = "\"" e "\""
  print e > FLAT
}
END {
  printf "[\n"
  first = 1
  for (i = 1; i <= n; i++) {
    c = order[i]
    if (!(c in list)) continue
    printf "%s  {\"category\": \"%s\", \"extensions\": [%s]}", (first ? "" : ",\n"), c, list[c]
    first = 0
  }
  printf "\n]\n"
  if (other != "") print "uncategorized (put them in extension-categories.txt):" other > "/dev/stderr"
}
