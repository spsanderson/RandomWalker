#' Generate Continuous-Time Random Walks with Renewal States
#'
#' @family Generator Functions
#' @family Continuous Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate one-dimensional random walks with exponential waiting times.
#' The internal state of each walk controls the mean time to its next jump.
#'
#' @details
#' Each walk starts at time zero in state zero. From state `k`, it waits an
#' exponentially distributed time with mean `beta * (k + 1)^(beta - 1) * dt`,
#' then jumps by either `-dx` or `dx` with equal probability. After the jump,
#' the state resets to zero with probability
#' `1 - ((k + 1) / (k + 2))^alpha` and otherwise increases by one.
#'
#' With `.beta = 1`, the mean wait is constant across states. With
#' `.beta > 1` it increases with the state, and with `.beta < 1` it
#' decreases. The reset parameter also affects how often each state is visited.
#' Setting `.alpha = 0` disables resets.
#'
#' @param .num_walks Positive integer. Number of independent walks.
#' @param .n Positive integer. Number of rows per walk, including the starting point.
#' @param .alpha Finite nonnegative number. Controls the probability of a reset.
#' @param .beta Positive finite number. Controls how the mean wait changes with state.
#' @param .dx Positive finite number. Distance moved at each jump.
#' @param .dt Positive finite number. Time scale for the mean wait.
#' @param .initial_value Finite number. Starting position of each walk.
#'
#' @return A tibble with one row per starting point or jump.
#' \describe{
#'   \item{`walk_number`}{Walk identifier stored as a factor.}
#'   \item{`step_number`}{Row index within a walk, starting at 1.}
#'   \item{`time_t`}{Elapsed time since the start of the walk.}
#'   \item{`internal_state`}{Internal state at this row, used to determine the next waiting time (0 at the start).}
#'   \item{`y`}{Position at this row (starting position on the first row; updated after each jump).}
#' }
#' Attributes record the input parameters, number of rows per walk
#' (`periods`), generator name (`fns`), and dimension count (`dimensions`).
#'
#' @examples
#' set.seed(123)
#' walks <- ctrw_renewal_walk(.num_walks = 2, .n = 20, .initial_value = 10)
#' head(walks)
#' summarize_walks(walks, y, walk_number)
#' visualize_walks(walks, .pluck = "y")
#'
#' @name ctrw_renewal_walk
NULL

#' @rdname ctrw_renewal_walk
#' @export
ctrw_renewal_walk <- function(.num_walks = 5, .n = 100, .alpha = 0.6,
                              .beta = 0.8, .dx = 0.5, .dt = 0.1,
                              .initial_value = 0) {
  counts <- list(.num_walks = .num_walks, .n = .n)
  for (argument in names(counts)) {
    value <- counts[[argument]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value) ||
        value < 1 || value > .Machine$integer.max || value != floor(value)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }

  parameters <- list(.alpha = .alpha, .beta = .beta, .dx = .dx,
                     .dt = .dt, .initial_value = .initial_value)
  for (argument in names(parameters)) {
    value <- parameters[[argument]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value)) {
      rlang::abort(paste(argument, "must be a finite number."))
    }
  }
  if (.alpha < 0) {
    rlang::abort(".alpha must be nonnegative.")
  }
  if (.beta <= 0 || .dx <= 0 || .dt <= 0) {
    rlang::abort(".beta, .dx, and .dt must be positive.")
  }

  num_walks <- as.integer(.num_walks)
  n <- as.integer(.n)
  walk_ids <- seq_len(num_walks)
  steps <- seq_len(n)

  generate_walk <- function(walk) {
    time <- numeric(n)
    state <- integer(n)
    position <- numeric(n)
    position[1L] <- .initial_value

    for (step in steps[-1L]) {
      previous <- step - 1L
      k <- state[previous]
      mean_wait <- .beta * (k + 1)^(.beta - 1) * .dt
      time[step] <- time[previous] + stats::rexp(1L) * mean_wait
      position[step] <- position[previous] + c(-.dx, .dx)[sample.int(2L, 1L)]

      reset <- -expm1(.alpha * log1p(-1 / (k + 2)))
      state[step] <- if (stats::runif(1L) < reset) 0L else k + 1L
    }

    if (any(!is.finite(time)) || any(diff(time) <= 0)) {
      rlang::abort("Waiting times must produce finite, strictly increasing times.")
    }
    if (any(!is.finite(position))) {
      rlang::abort("The jump distance and starting position produce non-finite positions.")
    }

    dplyr::tibble(walk_number = rep(walk, n), step_number = steps,
                  time_t = time, internal_state = state, y = position)
  }

  result <- dplyr::bind_rows(lapply(walk_ids, generate_walk))
  result$walk_number <- factor(result$walk_number, levels = walk_ids)

  metadata <- list(n = n, num_walks = num_walks, periods = n,
                   fns = "ctrw_renewal_walk", dimensions = 1L,
                   alpha = .alpha, beta = .beta, dx = .dx, dt = .dt,
                   initial_value = .initial_value)
  attributes(result) <- c(attributes(result), metadata)
  result
}
