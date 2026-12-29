#' Summarize the Fourier Spectra of Damped Random Walks
#'
#' @family Statistic Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Estimate the mean power and the covariance of Fourier coefficients and
#' powers across simulated walks. Optionally compare an observed series
#' with the simulated power at each frequency.
#'
#' @details
#' The transform uses the selected states in increasing step order, without
#' centering or detrending. For `n` observations, the bins follow [stats::fft()]
#' order, starting at zero frequency and including negative frequencies.
#' Power is the squared modulus of each coefficient divided by `n`.
#' Both covariance matrices use the sample denominator (number of walks
#' minus one). Entry `(i, j)` of the complex covariance uses the conjugate
#' of the centered coefficient at bin `j`.
#'
#' For a false-alarm test, supply independent walks simulated under the null
#' model with the same sampling interval and starting conditions as the
#' observed series. At each bin, if `b` of the `m` simulated powers equal or
#' exceed the observed power, the estimated probability is `(b + 1) / (m + 1)`.
#' These Monte Carlo probabilities apply to individual bins, with no adjustment
#' for searching multiple frequencies. This approach uses simulated spectra
#' in place of the analytic expansion in the reference.
#'
#' @param .data A data frame such as the output of [damped_random_walk()],
#'   with at least two distinct, nonmissing `walk_number` identifiers. Each
#'   walk must have the same unique, equally spaced numeric `step_number`
#'   values and finite numeric values on the selected axis.
#' @param .axis Axis column to analyze, one of `"x"`, `"y"`, or `"z"`.
#'   Default is `"y"`.
#' @param .observed Optional finite numeric vector of observed states in
#'   increasing step order, one per step. Default is `NULL`.
#'
#' @return A list with the following components.
#' \itemize{
#'   \item `mean_power` gives the average power at each frequency.
#'   \item `cov_power` is the covariance matrix of powers across frequencies.
#'   \item `coefficients` is a complex matrix with one row per walk in
#'     `walk_number` order and one column per frequency.
#'   \item `cov_coefficients` is the complex covariance matrix across frequencies.
#'   \item `false_alarm_probability` gives a probability per frequency when
#'     `.observed` is supplied.
#' }
#'
#' @references
#' Diaz Hernandez, A., Hazboun, J. S., Wright, D., & Varga, G. V. (2026).
#' *Significance of periodicity in AGN light curves with the Karhunen-Loeve
#' Expansion*. arXiv:2612.25642. \doi{10.48550/arXiv.2612.25642}
#'
#' @examples
#' set.seed(344)
#' walks <- damped_random_walk(20, 32)
#' signal <- sin(2 * pi * (0:31) / 8)
#' spectrum <- drw_spectral_summary(walks, .observed = signal)
#' # Four cycles over 32 steps correspond to the fifth bin, counting zero.
#' spectrum$false_alarm_probability[5]
#'
#' @name drw_spectral_summary
NULL

#' @rdname drw_spectral_summary
#' @export
drw_spectral_summary <- function(.data, .axis = "y", .observed = NULL) {
  # Checks
  if (!is.data.frame(.data) || !all(c("walk_number", "step_number") %in% names(.data))) {
    rlang::abort(".data must contain walk_number and step_number.")
  }
  if (!is.character(.axis) || length(.axis) != 1L || !.axis %in% c("x", "y", "z") ||
      !.axis %in% names(.data)) {
    rlang::abort(".axis must name an x, y, or z column in .data.")
  }
  if (!is.atomic(.data$walk_number) || !is.null(dim(.data$walk_number)) ||
      anyNA(.data$walk_number)) {
    rlang::abort("walk_number must contain nonmissing identifiers.")
  }
  finite_vector <- function(x) is.numeric(x) && is.null(dim(x)) && all(is.finite(x))
  for (column in c("step_number", .axis)) {
    if (!finite_vector(.data[[column]])) {
      rlang::abort(paste(column, "must contain only finite numbers."))
    }
  }

  walks <- dplyr::as_tibble(.data) |>
    dplyr::select(dplyr::all_of(c("walk_number", "step_number", .axis))) |>
    dplyr::arrange(.data$walk_number, .data$step_number)
  ids <- unique(walks$walk_number)
  if (length(ids) < 2L) {
    rlang::abort("At least two walks are required to estimate covariance.")
  }
  sizes <- tabulate(match(walks$walk_number, ids))
  n <- sizes[1L]
  steps <- walks$step_number[seq_len(n)]
  spacing <- diff(as.numeric(steps))
  if (any(sizes != n) || any(walks$step_number != steps) ||
      any(spacing <= 0) || !isTRUE(all.equal(spacing, rep(spacing[1L], n - 1L)))) {
    rlang::abort("All walks must share the same unique, equally spaced steps.")
  }
  if (!is.null(.observed) && (!finite_vector(.observed) || length(.observed) != n)) {
    rlang::abort(".observed must contain one finite number per step.")
  }

  # Transform all walks at once, then use one row per walk.
  paths <- matrix(walks[[.axis]], ncol = length(ids))
  coefficients <- t(stats::mvfft(paths))
  rownames(coefficients) <- as.character(ids)
  centered <- sweep(coefficients, 2, colMeans(coefficients))
  cov_coefficients <- crossprod(centered, Conj(centered)) / (length(ids) - 1L)
  amplitude <- Mod(coefficients)
  power <- amplitude^2 / n

  result <- list(mean_power = colMeans(power), cov_power = stats::cov(power),
                 coefficients = coefficients, cov_coefficients = cov_coefficients)
  if (!is.null(.observed)) {
    # Amplitudes have the same ranks as powers without squaring extreme values.
    observed <- Mod(stats::fft(.observed))
    exceedances <- colSums(sweep(amplitude, 2, observed, FUN = `>=`))
    result$false_alarm_probability <- (exceedances + 1) / (length(ids) + 1)
  }
  result
}
