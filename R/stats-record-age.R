#' Summarize Record Ages by Walk
#'
#' @family Statistic Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Measure the elapsed time between successive upper records in each walk and
#' calculate Pearson's correlation between consecutive record ages.
#'
#' @details
#' Observations are ordered by `step_number` within each `walk_number`. The
#' first observation is a record. Each subsequent value of `y` must strictly
#' exceed all previous values in its walk to set a new record. A record age
#' is the difference in `step_number` between two consecutive records.
#' Only completed intervals enter the summary.
#'
#' @param .data A data frame with `walk_number`, `step_number`, and `y`.
#'   Walk identifiers must be nonmissing. `step_number` and `y` must be finite
#'   numeric vectors, with unique step numbers within each walk.
#'
#' @return An ungrouped tibble with one row per observed `walk_number`,
#'   `n_records` (the number of completed record ages), `mean_record_age`,
#'   and `lag1_age_cor`. When no ages are completed, `n_records` is zero and
#'   the mean is `NA`. A mean beyond the numeric range is `Inf`. The
#'   correlation is `NA` when there are fewer than three ages or when
#'   either lagged series is constant.
#'
#' @references
#' Brémont, J., Voituriez, R., & Bénichou, O. (2026).
#' *Full Record Statistics of Saturating Self-Interacting Random Walks*.
#' Physical Review Letters, 137, 237102. \doi{10.1103/mrkp-r8dk}
#'
#' @seealso \code{\link{self_interacting_walk}()} for a generator with visit-dependent moves.
#'
#' @examples
#' walk <- data.frame(walk_number = 1, step_number = 1:7,
#'                    y = c(0, 1, 0, 2, 1, 2, 3))
#' record_age_stats(walk)
#'
#' @name record_age_stats
NULL

#' @rdname record_age_stats
#' @export
record_age_stats <- function(.data) {
  # Checks
  numeric_columns <- c("step_number", "y")
  required_columns <- c("walk_number", numeric_columns)
  if (!is.data.frame(.data) || !all(required_columns %in% names(.data))) {
    rlang::abort(".data must contain walk_number, step_number, and y.")
  }
  for (column in numeric_columns) {
    values <- .data[[column]]
    if (!is.numeric(values) || !is.null(dim(values)) || any(!is.finite(values))) {
      rlang::abort(paste(column, "must contain only finite numbers."))
    }
  }
  if (!is.atomic(.data$walk_number) || !is.null(dim(.data$walk_number)) ||
      anyNA(.data$walk_number) || anyDuplicated(.data[c("walk_number", "step_number")])) {
    rlang::abort("Walk identifiers must be present and steps must be unique within walks.")
  }

  dplyr::as_tibble(.data[required_columns]) |>
    dplyr::ungroup() |>
    dplyr::arrange(.data$step_number) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::summarise({
      records <- c(TRUE, diff(cummax(as.double(.data$y))) > 0)
      record_steps <- as.double(.data$step_number[records])
      ages <- diff(record_steps)
      age_scale <- 1
      if (any(is.infinite(ages))) {
        # Half-scale differences fit even across the full finite double range.
        age_scale <- 2
        ages <- diff(record_steps / age_scale)
      }

      dplyr::tibble(
        n_records = length(ages),
        mean_record_age = if (length(ages) == 0L) NA_real_ else mean(ages) * age_scale,
        lag1_age_cor = lag1_record_age_cor(ages)
      )
    }, .groups = "drop")
}

lag1_record_age_cor <- function(ages) {
  if (length(ages) < 3L) {
    return(NA_real_)
  }
  previous <- ages[-length(ages)]
  following <- ages[-1L]

  # Center before scaling to preserve small differences between similar ages.
  previous <- previous - min(previous)
  following <- following - min(following)
  previous_range <- max(previous)
  following_range <- max(following)
  if (previous_range == 0 || following_range == 0) {
    return(NA_real_)
  }

  stats::cor(previous / previous_range, following / following_range)
}
