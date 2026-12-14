#' Generate Cointegrated Random Walks
#'
#' @family Generator Functions
#' @family Continuous Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate walks with a shared random-walk trend, independent stationary
#' AR(1) residuals for each axis, and optional multiplicative event gates.
#'
#' @details
#' In one dimension, all walks share one trend. In two or three dimensions,
#' each walk draws its own trend and shares it across its axes. A generated
#' trend starts at `.initial_value` and adds independent normal increments at
#' each later step. Each series has its own normal AR(1) residual process,
#' initialized from its stationary distribution. With gates disabled,
#' differences between series sharing a trend cancel that trend.
#'
#' Supply `.trend` to use the same trend for every walk and axis in a call.
#' To continue a seeded one-dimensional simulation in batches, pass the
#' first walk's `trend` values to `.trend` in subsequent calls and continue
#' from the current random-number state.
#'
#' A single independent Bernoulli event is drawn at each step and shared by
#' all axes in that row. Each axis value is its trend plus its residual,
#' multiplied by `.event_scale` on event rows and by one otherwise.
#' Set `.event_prob = 0` to disable events or `.event_scale = 0` to set
#' the axis values to zero on event rows.
#'
#' @param .num_walks Positive integer number of walks. Default is 3.
#' @param .n Positive integer number of steps per walk. Default is 100.
#' @param .trend_sd Finite nonnegative standard deviation of the trend increments.
#'   Default is 0.2.
#' @param .ar_phi Finite AR(1) coefficient strictly between -1 and 1.
#'   Default is 0.6.
#' @param .ar_sd Finite nonnegative standard deviation of the AR(1) innovations.
#'   Default is 0.1.
#' @param .event_prob Probability of an event at each step, from 0 to 1.
#'   Default is 0.03.
#' @param .event_scale Finite nonnegative multiplier on event rows. Default is 0.25.
#' @param .initial_value Finite starting value of generated trends and offset for
#'   the cumulative statistics. Default is 0.
#' @param .dimensions Number of dimensions (1, 2, or 3). Default is 1.
#' @param .trend Optional numeric vector of `.n` finite trend levels shared
#'   by every walk and axis. A supplied trend is used as given. Default is
#'   `NULL`, which generates the trend from `.initial_value` and `.trend_sd`.
#'
#' @return An ungrouped tibble with a factor `walk_number`, an integer
#'   `step_number`, and the generated axis values in `y` (1D), `x` and `y` (2D),
#'   or `x`, `y`, and `z` (3D) according to `.dimensions`. The shared
#'   baseline is in `trend`, the event flag is in `event_gate`, and the
#'   stationary components are in `residual_x`, `residual_y`, or `residual_z`
#'   for the axes present.
#'
#'   Each axis has cumulative statistics by walk. For example, `cum_sum_y`,
#'   `cum_min_y`, `cum_max_y`, and `cum_mean_y` add `.initial_value` to the
#'   running sum, minimum, maximum, and mean of `y`. The product
#'   `cum_prod_y` is `.initial_value * cumprod(1 + y)` and is zero throughout
#'   when `.initial_value` is zero.
#'
#' @references
#' Si-Salem, T., Doroch, M., Michiardi, P., & Rossi, S. (2026).
#' *Tafsut: Temporal Abstractions for Forecasting through Syntheticity,
#' Universality, and Transfer*. arXiv:2611.38847.
#' \url{https://arxiv.org/abs/2611.38847}
#'
#' @seealso \code{\link{add_event_gates}} to gate the values of an existing walk.
#'
#' @examples
#' set.seed(324)
#' cointegrated_walk(.num_walks = 2, .n = 5, .dimensions = 2)
#'
#' set.seed(324)
#' pilot <- cointegrated_walk(.num_walks = 2, .n = 5)
#' cointegrated_walk(.num_walks = 3, .n = 5, .trend = pilot$trend[1:5])
#'
#' @name cointegrated_walk
NULL

#' @rdname cointegrated_walk
#' @export
cointegrated_walk <- function(.num_walks = 3, .n = 100, .trend_sd = 0.2,
                              .ar_phi = 0.6, .ar_sd = 0.1, .event_prob = 0.03,
                              .event_scale = 0.25, .initial_value = 0,
                              .dimensions = 1, .trend = NULL) {

  # Checks
  counts <- list(.num_walks = .num_walks, .n = .n)
  for (argument in names(counts)) {
    count <- counts[[argument]]
    if (length(count) != 1L || !is.numeric(count) || !is.finite(count) ||
        count < 1 || count > .Machine$integer.max || count != floor(count)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }
  scales <- list(.trend_sd = .trend_sd, .ar_sd = .ar_sd)
  for (argument in names(scales)) {
    value <- scales[[argument]]
    if (length(value) != 1L || !is.numeric(value) || !is.finite(value) || value < 0) {
      rlang::abort(paste(argument, "must be a finite nonnegative number."))
    }
  }
  if (length(.ar_phi) != 1L || !is.numeric(.ar_phi) || !is.finite(.ar_phi) ||
      abs(.ar_phi) >= 1) {
    rlang::abort(".ar_phi must be a finite number strictly between -1 and 1.")
  }
  if (length(.initial_value) != 1L || !is.numeric(.initial_value) ||
      !is.finite(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (length(.dimensions) != 1L || !is.numeric(.dimensions) || !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }
  if (!is.null(.trend) && (!is.numeric(.trend) || !is.null(dim(.trend)) ||
      length(.trend) != .n || any(!is.finite(.trend)))) {
    rlang::abort(".trend must be a numeric vector of .n finite trend levels.")
  }
  check_event_gate_parameters(.event_prob, .event_scale)

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  trend_sd <- as.numeric(.trend_sd)
  ar_phi <- as.numeric(.ar_phi)
  ar_sd <- as.numeric(.ar_sd)
  event_prob <- as.numeric(.event_prob)
  event_scale <- as.numeric(.event_scale)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  generate_trend <- function(num_steps) {
    initial_value + cumsum(c(0, stats::rnorm(num_steps - 1L, sd = trend_sd)))
  }
  shared_trend <- .trend
  if (is.null(shared_trend) && .dimensions == 1L) {
    shared_trend <- generate_trend(num_steps)
  }

  # Generate a single walk with a common trend and separate AR(1) residuals.
  ar_initial_scale <- sqrt((1 - abs(ar_phi)) * (1 + abs(ar_phi)))
  single_cointegrated_walk <- function(walk_id, num_steps) {
    trend <- shared_trend %||% generate_trend(num_steps)
    residuals <- purrr::map(dim_names, function(axis) {
      innovations <- stats::rnorm(num_steps, sd = ar_sd)
      innovations[1L] <- innovations[1L] / ar_initial_scale
      as.numeric(stats::filter(innovations, ar_phi, method = "recursive"))
    })
    event_gate <- stats::rbinom(num_steps, 1L, event_prob) == 1L
    multiplier <- dplyr::if_else(event_gate, event_scale, 1)
    walks_per_dim <- purrr::map(residuals, ~ apply_event_multiplier(trend + .x, multiplier))

    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps) |>
      dplyr::bind_cols(
        dplyr::tibble(trend = trend, event_gate = event_gate),
        dplyr::as_tibble(stats::setNames(residuals, paste0("residual_", dim_names)))
      )
  }

  walks <- purrr::map(seq_len(num_walks), ~ single_cointegrated_walk(.x, num_steps))

  # Compute all cumulative statistics in a single grouped operation.
  cum_exprs <- list()
  for (col in dim_names) {
    axis <- rlang::sym(col)
    cum_exprs[[paste0("cum_sum_", col)]] <- rlang::expr(!!initial_value + cumsum(!!axis))
    cum_exprs[[paste0("cum_prod_", col)]] <- if (initial_value == 0) 0 else {
      rlang::expr(!!initial_value * cumprod(1 + !!axis))
    }
    cum_exprs[[paste0("cum_min_", col)]] <- rlang::expr(!!initial_value + cummin(!!axis))
    cum_exprs[[paste0("cum_max_", col)]] <- rlang::expr(!!initial_value + cummax(!!axis))
    cum_exprs[[paste0("cum_mean_", col)]] <- rlang::expr(!!initial_value + cmean(!!axis))
  }

  res <- dplyr::bind_rows(walks) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  attr(res, "n") <- num_steps
  attr(res, "num_walks") <- num_walks
  attr(res, "periods") <- num_steps
  attr(res, "dimensions") <- as.integer(.dimensions)
  attr(res, "fns") <- "cointegrated_walk"
  attr(res, "trend_sd") <- trend_sd
  attr(res, "ar_phi") <- ar_phi
  attr(res, "ar_sd") <- ar_sd
  attr(res, "event_prob") <- event_prob
  attr(res, "event_scale") <- event_scale
  attr(res, "initial_value") <- initial_value
  res
}
