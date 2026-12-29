#' Estimate the Second Moment of Walk Increments
#'
#' @family Statistic Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Calculate the mean squared change in a walk's position at each requested lag.
#'
#' @details
#' Observations are ordered by `step_number` within each walk. For a lag
#' `k`, the estimate is `mean(diff(y, lag = k)^2)` on the selected axis.
#' All overlapping pairs are used. Lags count observations, even when step
#' numbers are unevenly spaced. For [dynamic_resistance_walk()], lag one
#' always gives one when there is at least one jump. Larger lags capture
#' reversals and repeated moves in the same direction.
#'
#' @param .data A data frame with nonmissing `walk_number`, finite numeric
#'   `step_number` unique within each walk, and a finite numeric axis column.
#' @param .lags Distinct positive integer observation lags. Default is 1.
#' @param .axis Name of the position column, one of `"x"`, `"y"`, or `"z"`.
#'   Default is `"y"`.
#'
#' @return An ungrouped tibble with `walk_number`, `lag`, and `second_moment`.
#'   Each walk has one row per requested lag, in the supplied order.
#'   The estimate is `NA` when the lag is at least the number of observations.
#'
#' @references
#' Weng, T. H. (2026). *Universality and Scaling Limits of Random Walks in
#' Dynamically Resampled Heavy-Tailed Resistance Environments*.
#' arXiv:2612.27202. \doi{10.48550/arXiv.2612.27202}
#'
#' @examples
#' set.seed(343)
#' walks <- dynamic_resistance_walk(2, 50, .dimensions = 2)
#' increment_second_moment(walks, .lags = c(1, 2, 5), .axis = "x")
#'
#' @name increment_second_moment
NULL

#' @rdname increment_second_moment
#' @export
increment_second_moment <- function(.data, .lags = 1, .axis = "y") {
  # Checks
  if (!is.data.frame(.data) || !all(c("walk_number", "step_number") %in% names(.data))) {
    rlang::abort(".data must contain walk_number and step_number.")
  }
  if (!is.character(.axis) || length(.axis) != 1L || !.axis %in% c("x", "y", "z") ||
      !.axis %in% names(.data)) {
    rlang::abort(".axis must name an x, y, or z column in .data.")
  }
  if (!is.numeric(.lags) || !is.null(dim(.lags)) || !length(.lags) ||
      any(!is.finite(.lags)) || any(.lags < 1 | .lags > .Machine$integer.max) ||
      any(.lags != floor(.lags)) || anyDuplicated(.lags)) {
    rlang::abort(".lags must be a vector of distinct positive integers.")
  }
  for (column in c("step_number", .axis)) {
    values <- .data[[column]]
    if (!is.numeric(values) || !is.null(dim(values)) || any(!is.finite(values))) {
      rlang::abort(paste(column, "must contain only finite numbers."))
    }
  }
  if (!is.atomic(.data$walk_number) || !is.null(dim(.data$walk_number)) ||
      anyNA(.data$walk_number)) {
    rlang::abort("walk_number must contain nonmissing identifiers.")
  }
  if (anyDuplicated(.data[c("walk_number", "step_number")])) {
    rlang::abort("step_number must be unique within each walk.")
  }

  lags <- as.integer(.lags)
  dplyr::as_tibble(.data) |>
    dplyr::transmute(.data$walk_number, .data$step_number,
                     position = as.numeric(.data[[.axis]])) |>
    dplyr::arrange(.data$step_number) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::reframe(
      lag = lags,
      second_moment = purrr::map_dbl(lags, function(k) {
        if (k >= length(.data$position)) return(NA_real_)
        increments <- diff(.data$position, lag = k)
        largest <- max(abs(increments))
        if (largest > sqrt(.Machine$double.xmax) && is.finite(largest)) {
          return(mean((increments / largest)^2) * largest * largest)
        }
        mean(increments^2)
      })
    )
}
