library(RandomWalker)

set.seed(88)
x <- random_normal_walk(.num_walks = 1, .n = 36, .samp = FALSE)
y <- random_normal_walk(.num_walks = 1, .n = 36, .samp = FALSE)
stopifnot(!isTRUE(all.equal(
  cor(x$y, y$y, method = "spearman"),
  cor(x$cum_sum_y, y$cum_sum_y, method = "spearman")
)))

# Build the reference from independent normal increments without the generator.
distance_cor <- function(x, y) {
  center <- function(z) {
    distances <- as.matrix(dist(z))
    swept <- sweep(distances, 1L, rowMeans(distances))
    sweep(swept, 2L, colMeans(swept))
  }
  a <- center(x)
  b <- center(y)
  sqrt(sum(a * b) / sqrt(sum(a^2) * sum(b^2)))
}

for (method in c("spearman", "kendall", "pearson", "distance")) {
  statistic <- if (method == "distance") {
    distance_cor
  } else {
    function(x, y) cor(x, y, method = method)
  }

  n_sim <- 73L
  alpha <- 0.15
  set.seed(12)
  result <- calibrate_walk_correlation(x, y, method, n_sim, alpha)
  set.seed(12)
  expected_null <- replicate(n_sim, abs(statistic(
    cumsum(rnorm(nrow(x))), cumsum(rnorm(nrow(y)))
  )))
  expected <- statistic(x$cum_sum_y, y$cum_sum_y)
  expected_increments <- statistic(diff(x$cum_sum_y), diff(y$cum_sum_y))
  expected_p <- (1 + sum(expected_null >= abs(expected))) / (n_sim + 1)
  critical <- sort(expected_null)[n_sim + 1L - floor(alpha * (n_sim + 1L))]
  stopifnot(
    inherits(result, "tbl_df"),
    nrow(result) == 1L,
    identical(result$method, method),
    isTRUE(all.equal(result$estimate, expected)),
    isTRUE(all.equal(result$increment_estimate, expected_increments)),
    isTRUE(all.equal(result$brownian_crit, critical)),
    identical(result$p_brownian, expected_p),
    identical(result$reject_h0, expected_p <= alpha),
    identical(result$reject_h0, abs(result$estimate) > result$brownian_crit)
  )
}

# Chronological alignment, explicit column selection, and reproducibility.
x$position <- 4 - 3 * x$cum_sum_y
set.seed(19)
aligned <- calibrate_walk_correlation(x, y, .method = "pearson", .n_sim = 19)
set.seed(19)
reordered <- calibrate_walk_correlation(x[rev(seq_len(nrow(x))), ], y,
                                        .method = "pearson", .n_sim = 19,
                                        .value_x = "position", .value_y = "cum_sum_y")
stopifnot(
  isTRUE(all.equal(reordered$estimate, -aligned$estimate)),
  isTRUE(all.equal(reordered$increment_estimate, -aligned$increment_estimate)),
  identical(reordered$brownian_crit, aligned$brownian_crit),
  identical(reordered$p_brownian, aligned$p_brownian)
)

# Distance correlation detects nonlinear dependence in walks with tied levels.
u <- rep(c(-2, -1, 0, 1, 2), 4)
v <- u^2
distance <- calibrate_walk_correlation(data.frame(y = u), data.frame(y = v),
                                       .method = "distance", .n_sim = 19)
stopifnot(
  cor(u, v) == 0,
  distance$estimate > 0,
  isTRUE(all.equal(distance$estimate, distance_cor(u, v)))
)

# Constant differences and a Monte Carlo budget too small for rejection.
edge <- calibrate_walk_correlation(data.frame(y = 1:5), data.frame(y = 5:1),
                                    .n_sim = 3)
stopifnot(
  isTRUE(all.equal(edge$estimate, -1)),
  identical(edge$increment_estimate, NA_real_),
  edge$p_brownian >= 1 / 4,
  edge$brownian_crit == 1,
  !edge$reject_h0
)
set.seed(31)
strong <- calibrate_walk_correlation(y, y, .n_sim = 19)
stopifnot(strong$p_brownian == 1 / 20, strong$reject_h0)

# Pearson correlation and first differences remain defined at large scales.
large <- data.frame(y = c(-1e308, 1e308, 0, 1e308))
small <- data.frame(y = c(-1e-300, 1e-300, 0, 1e-300))
scaled <- calibrate_walk_correlation(large, small, .method = "pearson", .n_sim = 3)
stopifnot(isTRUE(all.equal(scaled$estimate, 1)),
          isTRUE(all.equal(scaled$increment_estimate, 1)))

fails <- function(expr, expected) {
  result <- tryCatch(force(expr), error = identity)
  stopifnot(inherits(result, "error"),
            grepl(expected, conditionMessage(result), fixed = TRUE))
}
fails(calibrate_walk_correlation(x, y[-nrow(y), ]), "same number")
fails(calibrate_walk_correlation(x[1:2, ], y), "at least three")
fails(calibrate_walk_correlation(rbind(x, transform(x, walk_number = "2")), y),
      "exactly one walk")
fails(calibrate_walk_correlation(x, transform(y, step_number = step_number + 1)),
      "Step numbers must match")
fails(calibrate_walk_correlation(x, transform(y, step_number = 2 * step_number)),
      "consecutive")
fails(calibrate_walk_correlation(x, transform(y, step_number = NA_real_)), "step numbers")
fails(calibrate_walk_correlation(x, transform(y, cum_sum_y = Inf)), "finite numeric")
fails(calibrate_walk_correlation(x, transform(y, cum_sum_y = 1)), "varying positions")
fails(calibrate_walk_correlation(x, y, .value_y = "missing"), ".value_y")
fails(calibrate_walk_correlation(x, y, .n_sim = 1.5), ".n_sim")
fails(calibrate_walk_correlation(x, y, .alpha = 1), ".alpha")
fails(calibrate_walk_correlation(x, y, .method = "wrong"), "arg")
