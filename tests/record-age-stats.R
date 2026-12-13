library(RandomWalker)

# Records at steps 10, 12, 16, 19, and 24 produce ages 2, 4, 3, and 5.
# Ties and the time elapsed after the last record do not produce ages.
path <- data.frame(
  walk_number = factor(rep(1, 9)),
  step_number = c(10, 11, 12, 14, 16, 19, 21, 24, 27),
  y = c(-4, -4, -3, -5, 0, 2, 2, 3, 3),
  cum_max_y = rep(100, 9)
)
shuffled <- path[c(3, 1, 9, 5, 2, 4, 6, 8, 7), ]
stopifnot("record_age_stats is exported" = "record_age_stats" %in%
            getNamespaceExports("RandomWalker"))
ages <- record_age_stats(shuffled)
stopifnot(
  inherits(ages, "tbl_df"),
  identical(names(ages), c("walk_number", "n_records", "mean_record_age", "lag1_age_cor")),
  identical(ages$walk_number, factor(1)),
  identical(ages$n_records, 4L),
  identical(ages$mean_record_age, 3.5),
  isTRUE(all.equal(ages$lag1_age_cor, stats::cor(c(2, 4, 3), c(4, 3, 5))))
)

# Changing time units scales the mean age and preserves the correlation.
for (time_scale in c(1e-200, 1e200)) {
  rescaled <- path
  rescaled$step_number <- path$step_number * time_scale
  result <- record_age_stats(rescaled)
  stopifnot(
    identical(result$n_records, ages$n_records),
    isTRUE(all.equal(result$mean_record_age / time_scale, ages$mean_record_age)),
    isTRUE(all.equal(result$lag1_age_cor, ages$lag1_age_cor))
  )
}

# One age can exceed the double range while the mean is still representable.
limit <- .Machine$double.xmax
wide <- data.frame(walk_number = 1, step_number = limit * c(-1, 0.25, 0.5, 1),
                   y = 1:4)
wide_ages <- record_age_stats(wide)
stopifnot(identical(wide_ages$n_records, 3L),
          isTRUE(all.equal(wide_ages$mean_record_age / limit, 2 / 3)),
          isTRUE(all.equal(wide_ages$lag1_age_cor, -1)))
widest <- wide[c(1, 4), ]
stopifnot(identical(record_age_stats(widest)$mean_record_age, Inf))

# Walks with no ages, too few ages, or constant lagged ages stay in the result.
short_paths <- data.frame(
  walk_number = factor(rep(2:6, c(3, 3, 4, 5, 6))),
  step_number = sequence(c(3, 3, 4, 5, 6)),
  y = c(3:1, 0, -1, 1, 0, 1, 1, 2, 1:5, 0, 1, 2, 2, 3, 3)
)
combined <- rbind(path[c("walk_number", "step_number", "y")], short_paths)
combined <- dplyr::group_by(combined, step_number)
warnings_are_errors <- function(expr) withCallingHandlers(expr, warning = stop)
summaries <- warnings_are_errors(record_age_stats(combined))
stopifnot(
  !dplyr::is_grouped_df(summaries),
  identical(as.character(summaries$walk_number), as.character(1:6)),
  identical(summaries$n_records, c(4L, 0L, 1L, 2L, 4L, 3L)),
  isTRUE(all.equal(summaries$mean_record_age, c(3.5, NA, 2, 1.5, 1, 4 / 3))),
  identical(summaries$lag1_age_cor[-1L], rep(NA_real_, 5)),
  identical(warnings_are_errors(record_age_stats(path[0, ])), ages[0, ])
)

set.seed(1)
generated <- self_interacting_walk(1, 9, .bias_visited = 0, .initial_value = -4)
generated_ages <- warnings_are_errors(record_age_stats(generated))
stopifnot(identical(generated_ages$n_records, 8L),
          identical(generated_ages$mean_record_age, 1),
          identical(generated_ages$lag1_age_cor, NA_real_))

fails <- function(expr, message) {
  result <- tryCatch(force(expr), error = conditionMessage)
  stopifnot(is.character(result), grepl(message, result, fixed = TRUE))
}
fails(record_age_stats(path[, -3L]), ".data must contain walk_number, step_number, and y")
fails(record_age_stats(rbind(path, path[1, ])), "steps must be unique within walks")
missing_walk <- path
missing_walk$walk_number[1L] <- NA
fails(record_age_stats(missing_walk), "Walk identifiers must be present")
bad_step <- path
bad_step$step_number[1L] <- Inf
fails(record_age_stats(bad_step), "step_number must contain only finite numbers")
bad_position <- path
bad_position$y[1L] <- NA_real_
fails(record_age_stats(bad_position), "y must contain only finite numbers")
