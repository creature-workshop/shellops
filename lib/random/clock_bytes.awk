# Prints `count` byte values, one to a line, from awk's own generator
# seeded with `seed`. The same seed gives the same bytes, so they make a
# name unique and never make a secret. Both values arrive with -v.
#
#   -v count=2 -v seed=7  ->  two numbers from 0 to 255

function main(count, seed, __i) {
  srand(seed)
  for (__i = 0; __i < count; __i++) {
    print int(rand() * 256)
  }
}

BEGIN { main(count, seed) }
