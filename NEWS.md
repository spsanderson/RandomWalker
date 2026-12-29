---
editor_options: 
  markdown: 
    wrap: 72
---

# RandomWalker (development version)

## Breaking Changes
None

## New Features

1. Add `random_chiral_walk()` for persistent and chiral square-lattice walks and
  `chiral_signed_area()` to measure signed area along each path (#311).
2. Add `ctrw_renewal_walk()` for continuous-time walks with state-dependent
   waiting times and resets (#310).
3. Add `calibrate_walk_correlation()` to compare walk-level correlation with a
   Brownian null distribution and report first-difference correlation (#309).
4. Add `random_elephant_walk()` for memory-dependent random walks in one, two,
   or three dimensions (#326).
5. Add `adaptive_walk()` to choose a walk count from pilot variance and
   calculate residuals against a supplied baseline (#325).
6. Add `cointegrated_walk()` for walks with shared trends and AR(1) residuals,
   and `add_event_gates()` for applying multiplicative events to existing walks
   (#324).
7. Add `self_interacting_walk()` for walks with visit-dependent moves and
   `record_age_stats()` to summarize the time between upper records (#334).
8. Add `coupled_sde_walk()` for fine and coarse state-dependent diffusion
   paths driven by shared Brownian increments (#335).
9. Add `alternating_levy_walk()` for two-regime Pareto steps with optional
   first-exit tracking in a finite domain (#336).
10. Add `rw_escape_prob()` to measure one-step crossings between two groups,
    `greedy_escape_edge()` to suggest a directed link, and `random_graph_walk()`
    to simulate node visits in one to three dimensions. The generator uses
    a two-node graph by default (#342).
11. Add `dynamic_resistance_walk()` for walks with heavy-tailed edge
    resistances and lifetimes, and `increment_second_moment()` to measure
    mean squared position changes over observation lags (#343).
12. Add `damped_random_walk()` for mean-reverting paths in one to three
    dimensions and `drw_spectral_summary()` for Fourier coefficients, power
    summaries, covariance matrices, and per-frequency false-alarm estimates
    (#344).
13. Add `once_reinforced_walk()` to simulate lattice walks that reinforce
    each edge on its first crossing and track distance from the origin
    and cumulative site revisits (#345).
14. Add `branching_repellent_walk()` to simulate branching Gaussian populations
    in one to three dimensions with local repulsion, a population cap, and
    scaled particle positions (#346).
15. Add `volterra_cir_walk()` to simulate variance paths and track integrated
    variance in one to three dimensions using a nonnegative truncated update
    or an Euler update (#347).

## Minor Fixes and Improvements

1. `calibrate_walk_correlation()` now matches each walk's sampling settings
   by default. Use `.null_model = "brownian"` for the original calibration.


# RandomWalker 1.1.0

## Breaking Changes

None

## New Features

1. Fix #287 - Add function `double_pendulum_walk()` to create double-pendulum 
trajectories with randomized starting angles, static trajectory plots, and 
optional animation.

2. Fix #235 - Add function `custom_walk()` to generate a random walk using a 
custom function of your own. It must output a single value.

## Minor Fixes and Improvements

* Fix #289 - Make grouping optional in `summarize_walks()` and
  `summarise_walks()`, and support both dimension metadata attribute spellings.

1. Fix #252 - Update generating functions resulting in a 2.8x speed up or 82% faster.

# RandomWalker 1.0.0


## Breaking Changes

None

## New Features

1.  Fix #179 - Add function `random_wilcox_walk()` to generate a random
    walk using the Wilcoxon signed-rank test.
2.  Fix #178 - Add function `random_weibull_walk()` to generate a random
    walk using the Weibull distribution.
3.  Fix #177 - Add function `random_uniform_walk()` to generate a random
    walk using the Uniform distribution.
4.  Fix #176 - Add function `random_t_walk()` to generate a random walk
    using the Student's t-distribution.
5.  Fix #175 - Add function `random_smirnov_walk()` to generate a random
    walk using the Smirnov distribution.
6.  Fix #174 - Add function `random_wilcoxon_sr_walk()` to generate a
    random walk using the Wilcoxon signed-rank test with a specified
    number of steps.
7.  Fix #173 - Add function `random_poisson_walk()` to generate a
    random walk using the Poisson distribution.
8.  Fix #172 - Add function `random_negbinomial_walk()` to generate a
    random walk using the Negative Binomial distribution.
9.  Fix #171 - Add function `random_multinomial_walk()` to generate a 
    random walk using the Multinomial distribution.
10. Fix #170 - Add function `random_logistic_walk()` to generate a random
    walk using the Logistic distribution.
11. Fix #169 - Add function `random_lognormal_walk()` to generate a random
    walk using the Log-Normal distribution.
12. Fix #168 - Add function `random_hypergeometric_walk()` to generate a 
    walk using the Hypergeometric distribution.
13. Fix #167 - Add function `random_geometric_walk()` to generate a
    random walk using the geometric distribution.
14. Fix #166 - Add function `random_f_walk()` to generate a random walk using
    the F-distribution.
15. Fix #165 - Add function `random_chisquared_walk()` to generate a random walk
    using the Chi-Squared distribution.
16. Fix #164 - Add function `random_binomial_walk()` to generate a random walk using
    the Binomial distribution.
17. Fix #163 - Add function `random_gamma_walk()` to generate a random walk using
    the Gamma distribution.
18. Fix #162 - Add function `random_exponential_walk()` to generate a random walk using
    the Exponential distribution.
19. Fix #161 - Add function `random_cauchy_walk()` to generate a random walk using
    the Cauchy distribution.
20. Fix #160 - Add function `random_beta_walk()` to generate a random walk using
    the Beta distribution.
21. Fix #193 - Add function `random_displacement_walk()` to generate a random walk using
    a custom displacement function.

## Minor Fixes and Improvements

1. Fix #231 - Update `subset_walks()` to allow for a new parameter of `.value`
   to specify the column to subset by. It defaults to "y"
2. Fix #132 - Update `visualize_walks()` to allow `.pluck` to accept a vector of
   column names to pluck multiple graphs.
   
## Release Blog Post

<https://www.spsanderson.com/steveondata/posts/2025-08-19/>

# RandomWalker 0.3.0

## Breaking Changes

1.  Fix #107 - This change allows for the generation of random walks
    with up to 3 dimensions. Due to this what was the `x` column is now
    called `step_number` for all random walk functions including rw30().
    The `x` column is now the first dimension of a 2D/3D random walk.

## New Features

1.  Fix #105 - Add internal function `rand_walk_column_names()` to
    generate column names for random walks.
2.  Fix #142 - Add vector function `confidence_interval()` to generate
    confidence interval tibble.
3.  Fix #71 - Add function subset_walks() to subset random walks by max
    or min value.

## Minor Fixes and Improvements

1.  Fix #107 - Add `.dimensions` parameter to random walk functions to
    allow for the generation of random walks with up to 3 dimensions!

## Release Blog Post

<https://www.spsanderson.com/steveondata/posts/2025-05-09/>

# RandomWalker 0.2.0

## Breaking Changes

None

## New Features

1.  Fix #92 - Add Function `std_cum_sum_augment()` to calculate the
    cumulative sum of a random walk.
2.  Fix #93 - Add Function `std_cum_prod_augment()` to calculate the
    cumulative product of a random walk.
3.  Fix #94 - Add Function `std_cum_min_augment()` to calculate the
    cumulative minimum of a random walk.
4.  Fix #95 - Add Function `std_cum_max_augment()` to calculate the
    cumulative maximum of a random walk.
5.  Fix #96 - Add Function `std_cum_mean_augment()` to calculate the
    cumulative mean of a random walk.
6.  Fix #113 - Add Function `get_attributes()` to get attributes without
    the `row.names`
7.  Fix #123 - Add Function `running_quantile()` to calculate the
    running quantile of a given vector.

## Minor Improvements and Fixes

1.  Fix #117 - Add `.interactive` parameter to `visualize_walks()` to
    allow for interactive plots.
2.  Fix #120 - Add `.pluck` parameter to `visualize_walks()` to allow
    for plucking of specific graph of walks.

## Release Blog Post

<https://www.spsanderson.com/steveondata/posts/2024-10-24/>

# RandomWalker 0.1.0

## Breaking Changes

None

## New Features

1.  Fix #9 - Add Function `rw30()` to generate 30 random walks of 100
    steps each
2.  Fix #17 - Add Function `geometric_brownian_motion()` to generate
    Geometric Brownian Motion
3.  Fix #18 - Add Function `random_normal_drift_walk()` to generate
    Random Walk with Drift
4.  Fix #16 - Add Function `brownian_motion()` to generate Brownian
    Motion
5.  Fix #13 - Add Function `random_normal_walk()` to generate Random
    Walk
6.  Fix #30 - Add Function `discrete_walk()` to generate Discrete Random
    Walk
7.  Fix #43 - Add vectorized functions
8.  Fix #44 - Add Function `internal_rand_walk_helper()` to help
    generate common columns for random walks.
9.  Fix #34 - Add Function `euclidean_distance()` to calculate the
    Euclidean distance of a random walk.
10. Fix #33 - Add Function `visualize_walks()` to visualize random
    walks.
11. Fix #66 - Add Function `summarize_walks()` to summarize random
    walks.

## Minor Improvements and Fixes

None
