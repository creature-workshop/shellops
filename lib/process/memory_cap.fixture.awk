# A program that never stops growing: what the memory cap is there to kill.
BEGIN {
  s = "x"
  while (1) {
    s = s s
  }
}
