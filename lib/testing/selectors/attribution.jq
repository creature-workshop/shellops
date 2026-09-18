# The selections as the record carries them: per selector, its id,
# confidence, mode, the files it claimed and the tests it contributed.
#
#   input: the selections ([{id, confidence, mode, tests, claimed, unclaimed}])

map({ id, confidence, mode, claimed, tests: (.tests // {}) })
