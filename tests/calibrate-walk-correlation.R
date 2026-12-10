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

# Each reference pair uses fresh pools and the design of each input.
set.seed(309)
for (dimension in 1:3) {
  axis <- c("cum_sum_y", "cum_sum_x", "cum_sum_z")[dimension]
  a <- random_normal_walk(1, 30, .sample_size = 0.8, .dimensions = dimension)
  b <- random_normal_walk(1, 48, .sample_size = 0.5, .replace = FALSE,
                          .dimensions = dimension)
  for (method in c("spearman", "pearson", "kendall", "distance")) {
    statistic <- if (method == "distance") distance_cor else {
      function(x, y) cor(x, y, method = method)
    }
    set.seed(42)
    actual <- calibrate_walk_correlation(a, b, method, 79, .value_x = axis,
                                         .value_y = axis)
    set.seed(42)
    reference <- replicate(79, {
      u <- cumsum(sample(rnorm(30), 24, replace = TRUE))
      v <- cumsum(sample(rnorm(48), 24, replace = FALSE))
      abs(statistic(u, v))
    })
    stopifnot(
      isTRUE(all.equal(actual$estimate, statistic(a[[axis]], b[[axis]]))),
      isTRUE(all.equal(actual$brownian_crit, sort(reference)[76])),
      actual$p_brownian == (1 + sum(reference >= abs(actual$estimate))) / 80,
      actual$reject_h0 == (actual$p_brownian <= 0.05)
    )
  }
}

# A sampled walk can be paired with an unsampled walk in either order.
plain <- random_normal_walk(1, 24, .samp = FALSE)
calibrate <- function(left, right, model = "auto") {
  set.seed(123)
  calibrate_walk_correlation(left, right, .n_sim = 99, .null_model = model)
}
for (left in list(plain, a)) {
  right <- if (identical(left, plain)) a else plain
  result <- calibrate(left, right)
  stopifnot(identical(result, calibrate(left, right, "resampled")))
  set.seed(123)
  expected <- replicate(99, {
    u <- if (attr(left, "samp")) sample(rnorm(30), 24, TRUE) else rnorm(24)
    v <- if (attr(right, "samp")) sample(rnorm(30), 24, TRUE) else rnorm(24)
    abs(cor(cumsum(u), cumsum(v), method = "spearman"))
  })
  stopifnot(isTRUE(all.equal(result$brownian_crit, sort(expected)[95])))
}

# Check the original default sampling design and explicit Brownian override.
other <- random_normal_walk(1, 30)
set.seed(123)
expected <- replicate(99, abs(cor(cumsum(sample(rnorm(30), 24, TRUE)),
                                  cumsum(sample(rnorm(30), 24, TRUE)),
                                  method = "spearman")))
stopifnot(isTRUE(all.equal(calibrate(a, other)$brownian_crit, sort(expected)[95])))
bare <- data.frame(y = plain$cum_sum_y)
notice <- capture.output(fallback <- calibrate(a, bare), type = "message")
stopifnot(any(grepl(".data_y", notice, fixed = TRUE)),
          identical(fallback, calibrate(a, plain)),
          identical(calibrate(a, other, "brownian")$brownian_crit,
                    calibrate(plain, plain)$brownian_crit))
fails(calibrate(a, bare, "resampled"), ".data_y")
fails(calibrate(a, other, "invalid"), "arg")
fails(calibrate(a, structure(other, n = NA_real_)), ".data_y")
fails(calibrate(structure(a, replace = NA), other), ".data_x")
fails(calibrate(a, structure(other, samp_size = 12)), ".data_y")

# Warn once when either input is an Elephant walk, without changing results.
elephant <- random_elephant_walk(1, 24, .memory_prob = 1, .initial_bias = 1)
warning_text <- paste("Brownian calibration is not appropriate for Elephant walks;",
                      "its p-values can be too small even when the walks are independent.")
check_elephant_warning <- function(left, right, model = "auto", expected = TRUE) {
  warnings <- character()
  result <- withCallingHandlers(
    suppressMessages(calibrate(left, right, model)),
    warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  stopifnot(identical(warnings, if (expected) warning_text else character()))
  result
}

untagged <- elephant
attr(untagged, "fns") <- NULL
stopifnot(
  identical(check_elephant_warning(elephant, plain),
            calibrate(untagged, plain, "brownian")),
  identical(check_elephant_warning(plain, elephant),
            calibrate(plain, untagged, "brownian")),
  identical(check_elephant_warning(elephant, elephant, "brownian"),
            calibrate(untagged, untagged, "brownian")),
  identical(check_elephant_warning(plain, plain, expected = FALSE),
            calibrate(plain, plain))
)
fails(calibrate(elephant, plain, "resampled"), ".data_x")

# The adaptive wrapper preserves the source generator for the same warning.
wrapped_elephants <- adaptive_walk(
  random_elephant_walk, .n = 24, .pilot_walks = 2, .max_walks = 2,
  .memory_prob = 1, .initial_bias = 1
)
wrapped_normal_walks <- adaptive_walk(
  random_normal_walk, .n = 24, .pilot_walks = 2, .max_walks = 2,
  .samp = FALSE
)
wrapped <- wrapped_elephants[seq_len(24), ]
wrapped_normal <- wrapped_normal_walks[seq_len(24), ]

stopifnot(
  identical(attr(wrapped, "fns"), "adaptive_walk"),
  isTRUE(all.equal(wrapped$cum_sum_y, elephant$cum_sum_y)),
  identical(check_elephant_warning(wrapped, plain),
            calibrate(untagged, plain, "brownian")),
  identical(check_elephant_warning(plain, wrapped),
            calibrate(plain, untagged, "brownian")),
  identical(check_elephant_warning(wrapped, elephant, "brownian"),
            calibrate(untagged, untagged, "brownian")),
  identical(check_elephant_warning(wrapped_normal, plain, expected = FALSE),
            calibrate(wrapped_normal, plain)),
  identical(attr(wrapped, "source_fns"), "random_elephant_walk"),
  identical(attr(wrapped_normal, "source_fns"), "random_normal_walk")
)
