# The JSON type of the manifest's .testing value -- "object" (an inline testing
# block), "string" (a testmap path), or "null" (absent). Drives areas__load_areas_config's
# resolution branch in lib/areas/api.sh.

.testing | type
