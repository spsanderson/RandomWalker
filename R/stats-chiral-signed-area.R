#' Measure Signed Area of Two-Dimensional Walks
#'
#' @family Statistic Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description Computes the signed area swept by each two-dimensional walk.
#'
#' @details Positions are ordered by step number within each walk. The
#'   calculation closes an open path with a straight line from the last
#'   position to the first. Counterclockwise loops contribute positive area
#'   and clockwise loops contribute negative area. Contributions can cancel
#'   for paths that cross themselves. Walks with fewer than three positions
#'   have zero signed area.
#'
#' @param .data A walk returned by a RandomWalker generator, such as [random_chiral_walk()].
#'   The walk must have a `dimensions` attribute of 2 or greater and contain
#'   `walk_number`, `step_number`, `cum_sum_x`, and `cum_sum_y`. Only the x and y
#'   coordinates are used, so 3D walks are measured in the xy plane. Walk
#'   identifiers must be present. Steps must be finite and unique within each
#'   walk. Positions must be finite numbers.
#'
#' @return A tibble with one row per walk and columns `walk_number` and
#'   `signed_area` in squared units of the input coordinates.
#'
#' @examples
#' set.seed(123)
#' walks <- random_chiral_walk(.n = 5, .q_forward = 0, .q_right = 1,
#'                            .q_left = 0, .q_back = 0, .q_mix = 0,
#'                            .samp = FALSE, .dimensions = 2)
#' chiral_signed_area(walks)
#'
#' @name chiral_signed_area
NULL

#' @rdname chiral_signed_area
#' @export
chiral_signed_area <- function(.data) {
  atb <- get_attributes(.data)
  if (atb$dimensions < 2) {
    rlang::abort(".data must have at least 2 dimensions")
  }
  numeric_columns <- c("step_number", "cum_sum_x", "cum_sum_y")
  required_columns <- c("walk_number", numeric_columns)
  if (!is.data.frame(.data) || !all(required_columns %in% names(.data))) {
    rlang::abort(".data must contain walk_number, step_number, cum_sum_x, and cum_sum_y.")
  }
  for (column in numeric_columns) {
    values <- .data[[column]]
    if (!is.numeric(values) || !is.null(dim(values)) || any(!is.finite(values))) {
      rlang::abort(paste(column, "must contain only finite numbers."))
    }
  }
  if (anyNA(.data$walk_number) ||
      anyDuplicated(.data[c("walk_number", "step_number")])) {
    rlang::abort("Walk identifiers must be present and steps must be unique within walks.")
  }

  .data |>
    dplyr::ungroup() |>
    dplyr::arrange(.data[["step_number"]]) |>
    dplyr::group_by(.data[["walk_number"]]) |>
    #dplyr::group_by(walk_number) |>
    #dplyr::arrange(step_number, .by_group = TRUE) |>
    dplyr::summarize(
      signed_area = {
        x <- as.double(.data[["cum_sum_x"]])
        y <- as.double(.data[["cum_sum_y"]])
        x <- x - dplyr::first(x)
        y <- y - dplyr::first(y)
        next_x <- dplyr::lead(x, default = 0)
        next_y <- dplyr::lead(y, default = 0)
        sum(x * next_y - y * next_x) / 2
      },
      .groups = "drop"
    )
}
