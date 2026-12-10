library(RandomWalker)

stopifnot("adaptive_walk" %in% getNamespaceExports("RandomWalker"))

# Pilot endpoints are 1, 2, 3. Their sample variance is 1, so we need 5 walks.
calls <- integer()
fixture <- function(.num_walks, .n, scale) {
  calls <<- c(calls, .num_walks)
  id <- rep(seq_len(.num_walks), each = .n)
  step <- rep(seq_len(.n), times = .num_walks)
  data.frame(walk_number = id, step_number = step,
             y = scale * id + step - .n)
}
out <- adaptive_walk(fixture, .n = 3, .pilot_walks = 3, .se_target = 0.5,
                     .gamma = 1.2, scale = 1, .prior = 1:3)
stopifnot(
  identical(calls, c(3L, 2L)),
  identical(out$walk_number, factor(rep(1:5, each = 3))),
  identical(out$step_number, rep(1:3, 5)),
  identical(out$y, rep(c(1, 2, 3, 1, 2), each = 3) + out$step_number - 3),
  all(out$residual_y == out$y - out$step_number),
  identical(attr(out, "adaptive_n_walks"), 5L),
  identical(attr(out, "num_walks"), 5L),
  isTRUE(all.equal(attr(out, "estimated_se"), sqrt(1 / 5)))
)

# Default sampling returns fewer than .n rows. Keep the pilot and cap the budget.
set.seed(325)
pilot <- random_normal_walk(4, 10, .dimensions = 3, .initial_value = 2)
set.seed(325)
spatial <- adaptive_walk(.n = 10, .pilot_walks = 4, .max_walks = 6,
                         .se_target = 1e-8, .dimensions = 3, .initial_value = 2,
                         .prior = 0.1)
stopifnot(
  inherits(spatial, "tbl_df"), !dplyr::is_grouped_df(spatial),
  nrow(spatial) == 48L, attr(spatial, "periods") == 8L,
  attr(spatial, "dimensions") == 3L, attr(spatial, "n") == 10L,
  isTRUE(attr(spatial, "samp")), isTRUE(attr(spatial, "replace")),
  attr(spatial, "samp_size") == 8,
  attr(spatial, "adaptive_n_walks") == 6L,
  isTRUE(all.equal(attr(spatial, "estimated_se"),
                   stats::sd(pilot$y[pilot$step_number == 8]) / sqrt(6)))
)
for (axis in c("x", "y", "z")) {
  stopifnot(identical(spatial[[axis]][1:32], pilot[[axis]]),
            all(spatial[[paste0("residual_", axis)]] == spatial[[axis]] - 0.1))
  for (rows in split(seq_len(nrow(spatial)), spatial$walk_number)) {
    v <- spatial[[axis]][rows]
    stopifnot(
      all(spatial[[paste0("cum_sum_", axis)]][rows] == 2 + cumsum(v)),
      all(spatial[[paste0("cum_prod_", axis)]][rows] == 2 * cumprod(1 + v)),
      all(spatial[[paste0("cum_min_", axis)]][rows] == 2 + cummin(v)),
      all(spatial[[paste0("cum_max_", axis)]][rows] == 2 + cummax(v)),
      all(spatial[[paste0("cum_mean_", axis)]][rows] == 2 + cmean(v))
    )
  }
}

constant <- adaptive_walk(.n = 1, .pilot_walks = 3, .sd = 0, .dimensions = 2)
stopifnot(nrow(constant) == 3L, attr(constant, "estimated_se") == 0,
          identical(names(constant)[3:4], c("x", "y")),
          !"residual_y" %in% names(constant))

# A pilot variance of 2 and safety factor of 1.5 require exactly three walks.
boundary <- adaptive_walk(fixture, .n = 2, .pilot_walks = 2, .se_target = 1,
                          .gamma = 1.5, scale = 2, .prior = -1)
stopifnot(attr(boundary, "adaptive_n_walks") == 3L,
          summarize_walks(boundary, residual_y)$mean_val == mean(boundary$residual_y))

expect_error <- function(expr, pattern) {
  err <- tryCatch(expr, error = identity)
  stopifnot(inherits(err, "error"), grepl(pattern, conditionMessage(err), fixed = TRUE))
}
expect_error(adaptive_walk(.pilot_walks = 1), ".pilot_walks")
expect_error(adaptive_walk(.max_walks = 2), ".max_walks")
expect_error(adaptive_walk(.se_target = 0), ".se_target")
expect_error(adaptive_walk(.gamma = 1), ".gamma")
expect_error(adaptive_walk(.n = 2.5), ".n")
expect_error(adaptive_walk(.dimensions = 4), ".dimensions")
expect_error(adaptive_walk(.initial_value = Inf), ".initial_value")
expect_error(adaptive_walk(.num_walks = 3), ".num_walks")
expect_error(adaptive_walk(.prior = 1:2, .pilot_walks = 2), ".prior")
expect_error(adaptive_walk(function(...) data.frame(y = 1)), "walk_number")

# A seed initializes one stream across the pilot and all additional walks.
seeded <- adaptive_walk(random_displacement_walk, .seed = 42, .n = 8,
                        .pilot_walks = 2, .max_walks = 4, .se_target = 0.001)
after_batches <- .Random.seed
direct <- random_displacement_walk(.num_walks = 4, .n = 8, .seed = 42)
stopifnot(identical(seeded$y, direct$y),
          identical(seeded$walk_number, direct$walk_number),
          identical(after_batches, .Random.seed))

# Endpoints +/-s have sample variance 2*s^2. The budget is ceil(1.2 * 8).
opposite_endpoints <- function(.num_walks, .n, magnitude) {
  data.frame(walk_number = seq_len(.num_walks), step_number = 1L,
             y = rep_len(c(-magnitude, magnitude), .num_walks))
}
for (magnitude in c(1, 1e160, 1e-170, .Machine$double.xmax)) {
  scaled <- adaptive_walk(opposite_endpoints, .n = 1, .pilot_walks = 2,
                          .se_target = magnitude / 2, magnitude = magnitude)
  stopifnot(attr(scaled, "adaptive_n_walks") == 10L,
            isTRUE(all.equal(attr(scaled, "estimated_se") / magnitude, sqrt(2 / 10))))
}
