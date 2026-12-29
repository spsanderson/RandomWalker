#' Generate Random Walks with Dynamic Edge Resistances
#'
#' @family Generator Functions
#' @family Discrete Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate nearest-neighbor walks on the integer line. Each edge has a
#' random resistance that determines how readily the walker can cross it
#' and a random lifetime that determines when the resistance expires.
#'
#' @details
#' The first observation is the starting position. At each subsequent jump,
#' the two adjacent edges have rates equal to their reciprocal resistances.
#' The waiting time is exponential with rate equal to the sum of these rates.
#' The walker chooses an edge with probability proportional to its rate.
#' Traversing an edge in either direction uses the same resistance.
#'
#' Following the prototype in issue #343, each edge receives independent
#' unit-scale Pareto draws for resistance and lifetime on first inspection
#' and upon inspection after expiry. Rates stay fixed during a wait. This
#' approximates the paper's continuous renewal process by refreshing an
#' expired edge once at the next inspection. Each axis has its own clock
#' and edge history. Rows count observations at jumps, including the start.
#'
#' @param .num_walks Positive integer number of independent walks. Default is 5.
#' @param .n Positive integer number of rows per walk, including the starting
#'   position. Default is 300.
#' @param .alpha Resistance tail index, strictly between 0 and 1. Default is 0.7.
#' @param .beta Lifetime tail index, strictly between 0 and 1. Default is 0.6.
#' @param .initial_value Integer starting position on each axis and offset for
#'   cumulative statistics. All reachable positions must be exactly
#'   representable as doubles. Default is 0.
#' @param .dimensions Number of independent axes (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with a factor `walk_number`, integer
#'   `step_number`, and generated positions in `y` (1D), `x` and `y` (2D), or
#'   `x`, `y`, and `z` (3D) according to `.dimensions`.
#'
#'   Each axis has five cumulative statistics per walk. For example,
#'   `cum_sum_y`, `cum_min_y`, `cum_max_y`, and `cum_mean_y` add `.initial_value`
#'   to the running sum, minimum, maximum, and mean of the positions in `y`.
#'   `cum_prod_y` is `.initial_value * cumprod(1 + y)` and stays zero for
#'   a zero starting value. The simulation settings are stored as attributes.
#'
#' @references
#' Weng, T. H. (2026). *Universality and Scaling Limits of Random Walks in
#' Dynamically Resampled Heavy-Tailed Resistance Environments*.
#' arXiv:2612.27202. \doi{10.48550/arXiv.2612.27202}
#'
#' @seealso [increment_second_moment()] for mean squared changes over several lags.
#'
#' @examples
#' set.seed(343)
#' walks <- dynamic_resistance_walk(.num_walks = 2, .n = 30)
#' head(walks)
#' increment_second_moment(walks, .lags = c(1, 2, 5))
#'
#' @name dynamic_resistance_walk
NULL

#' @rdname dynamic_resistance_walk
#' @export
dynamic_resistance_walk <- function(.num_walks = 5, .n = 300, .alpha = 0.7,
                                    .beta = 0.6, .initial_value = 0,
                                    .dimensions = 1) {
  # Checks
  counts <- list(.num_walks = .num_walks, .n = .n)
  for (argument in names(counts)) {
    count <- counts[[argument]]
    if (!is.numeric(count) || length(count) != 1L || !is.finite(count) ||
        count < 1 || count > .Machine$integer.max || count != floor(count)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }
  indices <- list(.alpha = .alpha, .beta = .beta)
  for (argument in names(indices)) {
    index <- indices[[argument]]
    if (!is.numeric(index) || length(index) != 1L || !is.finite(index) ||
        index <= 0 || index >= 1) {
      rlang::abort(paste(argument, "must be strictly between 0 and 1."))
    }
  }
  if (!is.numeric(.initial_value) || length(.initial_value) != 1L ||
      !is.finite(.initial_value) || .initial_value != floor(.initial_value) ||
      abs(.initial_value) > 2^.Machine$double.digits - (.n - 1)) {
    rlang::abort(".initial_value must be an integer that allows exact unit steps.")
  }
  if (!is.numeric(.dimensions) || length(.dimensions) != 1L || !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  alpha <- as.numeric(.alpha)
  beta <- as.numeric(.beta)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  # Store times as scaled logarithms so even very small tail indices are safe.
  scale <- min(alpha, beta)
  generate_axis <- function(num_steps) {
    positions <- log_wait <- numeric(num_steps)
    resistance <- lifetime <- remaining <- numeric(2 * num_steps)
    last_seen <- integer(2 * num_steps)

    for (i in seq_len(num_steps - 1L)) {
      # Index each undirected edge by its left endpoint relative to the start.
      left <- num_steps + positions[i]
      right <- left + 1
      for (edge in left:right) {
        # Charge elapsed holds only on a revisit, as fractions of this lifetime.
        if (last_seen[edge] > 0L) {
          holds <- log_wait[last_seen[edge]:(i - 1L)]
          elapsed <- sum(exp((holds - lifetime[edge]) / scale))
          remaining[edge] <- remaining[edge] - elapsed
        }
        if (remaining[edge] <= 0) {
          draws <- -log1p(-stats::runif(2))
          resistance[edge] <- draws[1L]
          lifetime[edge] <- draws[2L] * (scale / beta)
          remaining[edge] <- 1
        }
        last_seen[edge] <- i
      }

      # Divide both conductances by the larger one and restore the time scale.
      lower <- min(resistance[left], resistance[right])
      left_rate <- exp((lower - resistance[left]) / alpha)
      right_rate <- exp((lower - resistance[right]) / alpha)
      rate <- left_rate + right_rate
      log_wait[i] <- lower * (scale / alpha) + scale * log(stats::rexp(1, rate))
      go_right <- stats::runif(1) < right_rate / rate
      positions[i + 1L] <- positions[i] + if (go_right) 1 else -1
    }
    initial_value + positions
  }

  # Generate a single walk with a separate edge environment for each axis.
  single_dynamic_resistance_walk <- function(walk_id, num_steps) {
    walks_per_dim <- purrr::map(dim_names, ~ generate_axis(num_steps))
    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps)
  }

  walks <- purrr::map(seq_len(num_walks), ~ single_dynamic_resistance_walk(.x, num_steps))

  # Compute all cumulative statistics in a single grouped operation.
  cum_exprs <- list()
  for (col in dim_names) {
    axis <- rlang::sym(col)
    cum_exprs[[paste0("cum_sum_", col)]] <- rlang::expr(cumsum(c(!!initial_value, !!axis))[-1L])
    cum_exprs[[paste0("cum_prod_", col)]] <- if (initial_value == 0) 0 else {
      rlang::expr(cumprod(c(!!initial_value, 1 + !!axis))[-1L])
    }
    cum_exprs[[paste0("cum_min_", col)]] <- rlang::expr(!!initial_value + cummin(!!axis))
    cum_exprs[[paste0("cum_max_", col)]] <- rlang::expr(!!initial_value + cummax(!!axis))
    cum_exprs[[paste0("cum_mean_", col)]] <- rlang::expr(!!initial_value + cmean(!!axis))
  }

  result <- dplyr::bind_rows(walks) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  metadata <- list(n = num_steps, num_walks = num_walks, periods = num_steps,
                   fns = "dynamic_resistance_walk", dimensions = as.integer(.dimensions),
                   alpha = alpha, beta = beta, initial_value = initial_value)
  attributes(result) <- c(attributes(result), metadata)
  result
}
