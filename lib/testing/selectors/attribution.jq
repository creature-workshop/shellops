# The selections as the record carries them: per selector, its id, trust,
# the files it claimed and the tests it contributed.
#
#   input: the selections ([{id, trust, tests, claimed, unclaimed}])

map({ id, trust, claimed, tests: (.tests // {}) })
