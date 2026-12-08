#' Calibrate Correlations Between Random Walks
#'
#' @family Statistic Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Compare the correlation between two random-walk paths with a simulated
#' Gaussian random-walk reference distribution. Also report the correlation between their
#' first differences.
#'
#' @details
#' Each input must contain one walk with at least three paired observations.
#' Each walk is sorted by `step_number` if that column is present and is read
#' in row order otherwise. Step numbers must be consecutive and must match
#' when both inputs supply them. The selected position columns must contain
#' finite numeric values and each must vary.
#'
#' The test compares one position column per input in any dimension.
#' Each simulation draws independent, mean-zero Gaussian increments for each
#' walk. For an unsampled walk, it accumulates one draw per observation.
#' For a sampled walk, it draws a fresh pool of `n` increments and samples
#' from it using the recorded `replace` setting before accumulating positions.
#' Repeated draws from the same pool can increase apparent correlation.
#'
#' The `samp` attribute identifies sampled walks. For these walks, `n` and
#' `replace` are required. The observed row count sets the simulation length,
#' which can be shorter than `samp_size` for a consecutive subset.
#' The reference assumes equally spaced observations and independent,
#' identically distributed increments with mean zero and finite positive
#' variance before sampling. Calibration is approximate for non-Gaussian
#' increments. It does not account for drift, persistent turns or other
#' sources of serial dependence.
#'
#' Pearson, Spearman, and Kendall use the absolute correlation in the test.
#' Distance uses the ordinary nonnegative sample distance correlation and
#' compares it with the upper tail of the null distribution. Distance and
#' Kendall can take longer for long walks.
#'
#' The Monte Carlo p-value is the number of simulated statistics at least as
#' large as the observed statistic, plus one, divided by `.n_sim + 1`.
#' The critical value uses the corresponding order statistic. When
#' `.alpha < 1 / (.n_sim + 1)`, the critical value is 1 and rejection is
#' impossible. Use [set.seed()] for reproducible simulations.
#'
#' @param .data_x,.data_y Data frames or tibbles containing one walk each.
#' @param .method Correlation method. One of `"spearman"`, `"kendall"`,
#'   `"pearson"`, or `"distance"`.
#' @param .n_sim Positive integer. Number of simulated walk pairs.
#' @param .alpha Significance level strictly between 0 and 1.
#' @param .value_x,.value_y Position column names as character strings.
#'   If `NULL`, use `cum_sum_y` when present and `y` otherwise.
#' @param .null_model How to simulate each input. `"auto"` follows its sampling
#'   attributes and reports a message when missing metadata requires a Brownian
#'   fallback. `"brownian"` disables resampling for both inputs. `"resampled"`
#'   requires sampling metadata for both inputs and follows each design,
#'   including `samp = FALSE` for an unsampled walk.
#'
#' @return A one-row tibble with these columns:
#' \describe{
#'   \item{`method`}{The correlation method.}
#'   \item{`estimate`}{Correlation between the selected path levels.}
#'   \item{`increment_estimate`}{Correlation between first differences, or
#'     `NA_real_` when either walk has constant increments. This is descriptive.}
#'   \item{`brownian_crit`}{Critical value from the simulated null distribution.}
#'   \item{`p_brownian`}{Monte Carlo p-value for the level correlation.}
#'   \item{`reject_h0`}{Whether the level correlation test rejects independence.}
#' }
#'
#' @examples
#' set.seed(123)
#' walk_x <- random_normal_walk(.num_walks = 1, .n = 50, .samp = FALSE)
#' walk_y <- random_normal_walk(.num_walks = 1, .n = 50, .samp = FALSE)
#' calibrate_walk_correlation(walk_x, walk_y, .n_sim = 99)
#' calibrate_walk_correlation(walk_x, walk_y, .method = "distance", .n_sim = 99)
#'
#' # Both walks have 50 positions. Only the first uses replacement.
#' sampled <- random_normal_walk(1, 100, .sample_size = 0.5)
#' calibrate_walk_correlation(sampled, walk_y, .null_model = "resampled", .n_sim = 99)
#'
#' @name calibrate_walk_correlation
NULL

#' @rdname calibrate_walk_correlation
#' @export
calibrate_walk_correlation <- function(.data_x, .data_y,
                                       .method = c("spearman", "kendall",
                                                   "pearson", "distance"),
                                       .n_sim = 1000, .alpha = 0.05,
                                       .value_x = NULL, .value_y = NULL,
                                       .null_model = c("auto", "brownian", "resampled")) {
  method <- match.arg(.method)
  model <- match.arg(.null_model)
  if (!is.numeric(.n_sim) || length(.n_sim) != 1L || !is.finite(.n_sim) ||
      .n_sim < 1 || .n_sim > .Machine$integer.max || .n_sim != floor(.n_sim)) {
    rlang::abort(".n_sim must be a positive integer.")
  }
  if (!is.numeric(.alpha) || length(.alpha) != 1L || !is.finite(.alpha) ||
      .alpha <= 0 || .alpha >= 1) {
    rlang::abort(".alpha must be strictly between 0 and 1.")
  }

  x <- walk_correlation_path(.data_x, .value_x, ".data_x", ".value_x")
  y <- walk_correlation_path(.data_y, .value_y, ".data_y", ".value_y")
  n <- length(x$levels)
  if (n != length(y$levels)) {
    rlang::abort(".data_x and .data_y must have the same number of observations.")
  }
  if (!is.null(x$steps) && !is.null(y$steps) && !all(x$steps == y$steps)) {
    rlang::abort("Step numbers must match between .data_x and .data_y.")
  }

  correlation <- if (method == "distance") {
    walk_distance_correlation
  } else if (method == "pearson") {
    function(x, y) stats::cor(x / max(abs(x)), y / max(abs(y)))
  } else {
    function(x, y) stats::cor(x, y, method = method)
  }

  estimate <- correlation(x$levels, y$levels)
  x_increment <- diff(x$levels)
  y_increment <- diff(y$levels)
  if (any(!is.finite(x_increment))) {
    x_increment <- diff(x$levels / max(abs(x$levels)))
  }
  if (any(!is.finite(y_increment))) {
    y_increment <- diff(y$levels / max(abs(y$levels)))
  }
  increments_vary <- any(x_increment != x_increment[1L]) &&
    any(y_increment != y_increment[1L])
  increment_estimate <- if (increments_vary) {
    correlation(x_increment, y_increment)
  } else {
    NA_real_
  }

  simulate_x <- walk_null_generator(.data_x, n, model, ".data_x")
  simulate_y <- walk_null_generator(.data_y, n, model, ".data_y")
  null_statistics <- numeric(.n_sim)
  for (i in seq_len(.n_sim)) {
    # Draw in a fixed order, independent of how the method evaluates arguments.
    simulated_x <- simulate_x()
    simulated_y <- simulate_y()
    null_statistics[i] <- abs(correlation(simulated_x, simulated_y))
  }

  observed <- abs(estimate)
  denominator <- .n_sim + 1
  p_value <- (1 + sum(null_statistics >= observed)) / denominator
  tail_size <- sum(seq_len(.n_sim) / denominator <= .alpha)
  critical <- if (tail_size == 0L) {
    1
  } else {
    index <- denominator - tail_size
    sort(null_statistics, partial = index)[index]
  }

  dplyr::tibble(method = method, estimate = estimate,
                increment_estimate = increment_estimate,
                brownian_crit = critical, p_brownian = p_value,
                reject_h0 = p_value <= .alpha)
}

walk_null_generator <- function(data, n, model, data_arg) {
  brownian <- function() cumsum(stats::rnorm(n))
  sampled <- attr(data, "samp", exact = TRUE)
  if (model == "brownian" || identical(sampled, FALSE)) {
    return(brownian)
  }

  pool <- attr(data, "n", exact = TRUE)
  replace <- attr(data, "replace", exact = TRUE)
  size <- attr(data, "samp_size", exact = TRUE)
  if (is.null(sampled) || is.null(pool) || is.null(replace)) {
    if (model == "resampled") {
      rlang::abort(paste(data_arg, "requires sampling metadata for resampled calibration."))
    }
    message(data_arg, " has incomplete sampling metadata. Assuming a Brownian walk.")
    return(brownian)
  }

  # A consecutive subset can contain fewer rows than the original sample.
  valid_count <- function(value) {
    is.numeric(value) && length(value) == 1L && is.finite(value) &&
      value >= n && value <= .Machine$integer.max && value == floor(value)
  }
  if (!isTRUE(sampled) || !is.logical(replace) || length(replace) != 1L ||
      is.na(replace) || !valid_count(pool) ||
      (!is.null(size) && (!valid_count(size) || size > pool))) {
    rlang::abort(paste(data_arg, "has inconsistent sampling metadata."))
  }
  function() cumsum(sample(stats::rnorm(pool), n, replace = replace))
}

walk_correlation_path <- function(data, column, data_arg, column_arg) {
  if (!is.data.frame(data) || nrow(data) < 3L) {
    rlang::abort(paste(data_arg, "must be a data frame with at least three observations."))
  }
  if ("walk_number" %in% names(data) &&
      (anyNA(data$walk_number) || !all(data$walk_number == data$walk_number[1L]))) {
    rlang::abort(paste(data_arg, "must contain exactly one walk with a valid walk_number."))
  }
  if (is.null(column)) {
    column <- if ("cum_sum_y" %in% names(data)) "cum_sum_y" else "y"
  }
  if (!is.character(column) || length(column) != 1L || is.na(column) ||
      !column %in% names(data)) {
    rlang::abort(paste(column_arg, "must name an existing position column in", data_arg))
  }

  levels <- data[[column]]
  if (!is.numeric(levels) || !is.null(dim(levels)) || any(!is.finite(levels))) {
    rlang::abort(paste(data_arg, "must contain finite numeric positions in", column))
  }
  if (all(levels == levels[1L])) {
    rlang::abort(paste(data_arg, "must contain varying positions in", column))
  }

  steps <- data[["step_number"]]
  if (!is.null(steps)) {
    if (!is.numeric(steps) || !is.null(dim(steps)) || any(!is.finite(steps))) {
      rlang::abort(paste(data_arg, "must contain finite numeric step numbers."))
    }
    order_steps <- order(steps)
    steps <- steps[order_steps]
    if (any(diff(steps) != 1)) {
      rlang::abort(paste(data_arg, "must contain consecutive step numbers."))
    }
    levels <- levels[order_steps]
  }
  list(levels = as.double(levels), steps = steps)
}

walk_distance_correlation <- function(x, y) {
  center_distances <- function(values) {
    values <- values / max(abs(values))
    distances <- abs(outer(values, values, "-"))
    means <- rowMeans(distances)
    distances - outer(means, means, "+") + mean(means)
  }

  a <- center_distances(x)
  b <- center_distances(y)
  squared <- sum(a * b) / sqrt(sum(a * a) * sum(b * b))
  sqrt(max(0, min(1, squared)))
}
