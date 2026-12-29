library(RandomWalker)

# Generation zero contains the founder, then each particle splits in two.
stopifnot(exists("branching_repellent_walk", mode = "function"))
tree <- branching_repellent_walk(.n = 3, .sd = 0)
sizes <- c(1L, 2L, 4L, 8L)
stopifnot(
  inherits(tree, "tbl_df"), !inherits(tree, "grouped_df"),
  identical(tree$step_number, rep(1:4, sizes)),
  identical(tree$particle_number, sequence(sizes)),
  identical(tree$y, numeric(15))
)

# Reproduce the sequential candidate selection in issue #346.
set.seed(346)
particles <- 0
expected <- particles
for (g in 1:4) {
  placed <- numeric()
  for (parent in rep(particles, each = 2L)) {
    proposals <- parent + stats::rnorm(5)
    counts <- vapply(proposals, function(p) sum(abs(p - placed) < 0.5), numeric(1))
    child <- if (!length(placed)) proposals[1] else {
      sample(proposals, 1, prob = exp(-1.5 * counts))
    }
    placed <- c(placed, child)
  }
  particles <- placed
  expected <- c(expected, particles)
}
expected_seed <- .Random.seed
set.seed(346)
tree <- branching_repellent_walk(.n = 4)
stopifnot(identical(tree$y, expected), identical(.Random.seed, expected_seed))

# Equal penalties must still give uniform weights, even at extreme scales.
set.seed(346)
uniform <- branching_repellent_walk(.n = 3, .penalty = 0)
set.seed(346)
crowded <- branching_repellent_walk(.n = 3, .repel_dist = 1e200, .penalty = 1e308)
stopifnot(identical(crowded$y, uniform$y))

# Each candidate is one point. Its coordinates share a single selection.
for (d in 2:3) {
  axes <- c("x", "y", "z")[seq_len(d)]
  set.seed(346)
  first <- matrix(stats::rnorm(6 * d), ncol = d, byrow = TRUE)[1, ]
  candidates <- matrix(stats::rnorm(6 * d), ncol = d, byrow = TRUE)
  close <- apply(candidates, 1, function(p) sqrt(sum((p - first)^2)) < 2)
  pick <- sample.int(6, 1, prob = exp(-10 * close))
  positions <- rbind(0, first, candidates[pick, ])

  set.seed(346)
  tree <- branching_repellent_walk(.n = 1, .dimensions = d, .n_candidates = 6,
                                   .repel_dist = 2, .penalty = 10)
  stopifnot(identical(intersect(names(tree), c("x", "y", "z")), axes))
  for (i in seq_along(axes)) {
    stopifnot(identical(tree[[axes[i]]], unname(positions[, i])),
              identical(tree[[paste0(axes[i], "_scaled")]],
                        unname(positions[, i]) * 2^(-(tree$step_number - 1) / 3)))
  }
}

# At the cap, sample offspring slots without replacement before placing them.
set.seed(346)
expected <- 0
particles <- 0
for (g in 1:4) {
  parents <- rep(particles, each = 2)
  if (length(parents) > 3) parents <- parents[sample.int(length(parents), 3)]
  particles <- parents + stats::rnorm(length(parents), sd = 0.7)
  expected <- c(expected, particles)
}
set.seed(346)
capped <- branching_repellent_walk(.n_gen = 4, .sd = 0.7, .max_particles = 3,
                                    .n_candidates = 1)
stopifnot(identical(capped$y, expected),
          identical(capped$step_number, rep(1:5, c(1, 2, 3, 3, 3))),
          identical(capped$y_scaled, expected * 2^(-(capped$step_number - 1) / 3)))

# A seeded batch must consume the same draws as consecutive populations.
for (d in 1:3) {
  set.seed(346)
  batch <- branching_repellent_walk(.num_walks = 2, .n = 4, .dimensions = d,
                                     .max_particles = 5)
  after <- .Random.seed
  stopifnot(identical(batch$walk_number, factor(rep(1:2, each = 17))))
  set.seed(346)
  for (id in 1:2) {
    single <- branching_repellent_walk(.n = 4, .dimensions = d, .max_particles = 5)
    for (col in setdiff(names(single), "walk_number")) {
      stopifnot(identical(single[[col]], batch[[col]][batch$walk_number == id]))
    }
  }
  stopifnot(identical(.Random.seed, after))
}

# Statistics accumulate over particle rows in generation order for each walk.
set.seed(346)
offset <- branching_repellent_walk(2, 4, .dimensions = 3, .max_particles = 5,
                                   .initial_value = -2)
for (walk in split(offset, offset$walk_number)) {
  for (axis in c("x", "y", "z")) {
    values <- walk[[axis]]
    stopifnot(identical(values, batch[[axis]][batch$walk_number == walk$walk_number[1]]))
    expected <- list(
      sum = -2 + cumsum(values), prod = -2 * cumprod(1 + values),
      min = -2 + cummin(values), max = -2 + cummax(values),
      mean = -2 + cumsum(values) / seq_along(values)
    )
    for (stat in names(expected)) {
      actual <- walk[[paste("cum", stat, axis, sep = "_")]]
      stopifnot(isTRUE(all.equal(actual, expected[[stat]])))
    }
  }
}

# Starting inside the accumulation prevents avoidable overflow.
set.seed(3)
large <- branching_repellent_walk(1, 1, .sd = 1.5e308, .n_candidates = 1,
                                  .initial_value = 1e308)
stopifnot(is.infinite(sum(large$y)), all(is.finite(large$cum_sum_y)))
for (start in c(0, 1e-200)) {
  set.seed(346)
  large <- branching_repellent_walk(1, 1, .sd = 1e180, .initial_value = start)
  stopifnot(is.infinite(prod(1 + large$y)), all(is.finite(large$cum_prod_y)),
            isTRUE(all.equal(large$cum_prod_y,
                             cumprod(c(start, 1 + large$y))[-1])))
}

# A zero radius disables repulsion, including for coincident candidates.
flat <- branching_repellent_walk(.n = 2, .sd = 0, .repel_dist = 0)
stopifnot(identical(flat$y, numeric(7)))

# Validate before drawing, including the size of the whole output.
bad_inputs <- list(
  .num_walks = list(0, NA, Inf, 1.2, "1"),
  .n = list(-1, 2.5, Inf, 2^31 - 1, NULL),
  .n_gen = list(-1, 2.5, NA, 1:2),
  .max_particles = list(0, 1.1, 2^31, matrix(2)),
  .n_candidates = list(0, NA, 1.5, 2^31),
  .sd = list(-1, TRUE, NA_real_),
  .repel_dist = list(-1, Inf, 1:2),
  .penalty = list(-1, NA, "1"),
  .initial_value = list(NaN, -Inf, matrix(1)),
  .dimensions = list(0, 1.5, 4, "1", 1:2)
)
set.seed(346)
before <- .Random.seed
for (argument in names(bad_inputs)) {
  for (value in bad_inputs[[argument]]) {
    args <- list(.n = 1)
    args[argument] <- list(value)
    error <- tryCatch(do.call(branching_repellent_walk, args), error = identity)
    stopifnot(inherits(error, "error"),
              grepl(argument, conditionMessage(error), fixed = TRUE),
              identical(.Random.seed, before))
  }
}
stopifnot(inherits(try(branching_repellent_walk(.n = 2, .n_gen = 3), silent = TRUE),
                   "try-error"),
          inherits(try(branching_repellent_walk(2, 30, .max_particles = 2^30),
                       silent = TRUE), "try-error"),
          identical(.Random.seed, before))

# Report particle observations separately from the number of generations.
founder <- branching_repellent_walk(.n = 0)
stopifnot(identical(founder$y, 0), identical(founder$y_scaled, 0),
          identical(.Random.seed, before),
          identical(attr(batch, "fns"), "branching_repellent_walk"),
          identical(attr(batch, "num_walks"), 2L),
          identical(attr(batch, "n_gen"), 4L),
          identical(attr(batch, "max_particles"), 5L),
          identical(attr(batch, "dimensions"), 3L))
stats <- summarize_walks(batch, particle_number, walk_number)
stopifnot(identical(stats$obs, c(17L, 17L)), all(stats$dimensions == 3L))
if (requireNamespace("ggplot2", quietly = TRUE)) {
  plot <- visualize_walks(batch, .pluck = "y_scaled")
  stopifnot(inherits(plot, "ggplot"))
}
