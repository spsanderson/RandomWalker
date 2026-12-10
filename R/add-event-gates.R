#' Add Event Gates to Random Walks
#'
#' @family Utility Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Append event-gated versions of the coordinate columns in an existing walk
#' table.
#'
#' @details
#' Each row receives an independent Bernoulli event. On event rows, all
#' coordinate values are multiplied by `.event_scale`. Otherwise, the
#' multiplier is one. Use `.event_scale = 0` to set gated coordinate values
#' to zero on event rows.
#'
#' @param .data A data frame with `walk_number`, `step_number`, and at least
#'   one numeric axis column named `x`, `y`, or `z`. Output column names
#'   must be available.
#' @inheritParams cointegrated_walk
#'
#' @return The input with an `event_multiplier` column and one column per axis
#'   present (`gated_x`, `gated_y`, or `gated_z`). Row order, identifiers,
#'   original coordinates, and existing cumulative statistics are preserved.
#'
#' @seealso \code{\link{cointegrated_walk}} for simulation with built-in event gates.
#'
#' @examples
#' set.seed(324)
#' walks <- random_elephant_walk(.num_walks = 2, .n = 5)
#' add_event_gates(walks, .event_prob = 0.5, .event_scale = 0)
#'
#' @name add_event_gates
NULL

#' @rdname add_event_gates
#' @export
add_event_gates <- function(.data, .event_prob = 0.03, .event_scale = 0.25) {
  # Checks
  if (!is.data.frame(.data) || !all(c("walk_number", "step_number") %in% names(.data))) {
    rlang::abort(".data must contain walk_number and step_number columns.")
  }
  axes <- intersect(c("x", "y", "z"), names(.data))
  if (!length(axes) || !all(purrr::map_lgl(axes, function(axis) {
    is.numeric(.data[[axis]]) && is.null(dim(.data[[axis]]))
  }))) {
    rlang::abort(".data must have numeric axis columns named x, y, or z.")
  }
  gated_names <- paste0("gated_", axes)
  conflicts <- intersect(c("event_multiplier", gated_names), names(.data))
  if (length(conflicts)) {
    rlang::abort(paste("Event gate columns already exist:", paste(conflicts, collapse = ", ")))
  }
  check_event_gate_parameters(.event_prob, .event_scale)

  event_gate <- stats::rbinom(nrow(.data), 1L, .event_prob) == 1L
  multiplier <- dplyr::if_else(event_gate, as.numeric(.event_scale), 1)
  .data$event_multiplier <- multiplier
  .data[gated_names] <- purrr::map(axes, ~ apply_event_multiplier(.data[[.x]], multiplier))
  .data
}

check_event_gate_parameters <- function(event_prob, event_scale) {
  if (length(event_prob) != 1L || !is.numeric(event_prob) ||
      !is.finite(event_prob) || event_prob < 0 || event_prob > 1) {
    rlang::abort(".event_prob must be a number between 0 and 1.")
  }
  if (length(event_scale) != 1L || !is.numeric(event_scale) ||
      !is.finite(event_scale) || event_scale < 0) {
    rlang::abort(".event_scale must be a finite nonnegative number.")
  }
}

apply_event_multiplier <- function(values, multiplier) {
  # A closed gate sets the result to zero even if the ungated value overflowed.
  values[multiplier == 0] <- 0
  values * multiplier
}
