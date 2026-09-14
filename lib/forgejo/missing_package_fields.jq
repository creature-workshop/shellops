# The package-file option keys a caller left empty, space-separated, so an
# upload can name what it lacks in one line; nothing when all four are set.
#
#   {"filepath":"a","filename":"","package":"p","version":""}  ->  filename version

[("filepath", "filename", "package", "version") as $key
  | select((.[$key] // "") == "")
  | $key]
| join(" ")
