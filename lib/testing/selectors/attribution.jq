# The selections as the record carries them: per selector, its id,
# confidence, the files it claimed and the tests it contributed.
#
#   input: the selections ([{id, confidence, tests, claimed, unclaimed}])

map({ id, confidence, claimed, tests: (.tests // {}) })
