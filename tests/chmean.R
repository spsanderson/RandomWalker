library(RandomWalker)

# Every prefix of a constant vector has the same harmonic mean.
stopifnot(identical(chmean(rep(8, 4)), rep(8, 4)))

# Unequal values distinguish the harmonic mean from other cumulative means.
stopifnot(isTRUE(all.equal(chmean(c(2, 4, 8)), c(2, 8 / 3, 24 / 7))))
stopifnot(identical(chmean(numeric()), numeric()))
