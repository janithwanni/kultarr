#' Two simulated classes with several decision boundaries
#'
#' Points drawn uniformly on the unit square and labelled by a set of
#' boundaries of different kinds, so that anchors can be compared with a known
#' truth. Class `"A"` holds a block in the bottom left corner
#' (`x1 < 0.25` and `x2 < 0.35`), the region below the oblique line
#' `x2 = 0.15 + 0.8 * x1` for `0.25 <= x1 < 0.7`, and everything with
#' `x1 >= 0.7`, except a wedge in the bottom right corner below the line
#' `x2 = 0.8 * x1 - 0.4`, which is class `"B"`. All other points are class
#' `"B"`.
#'
#' `multitwo4` uses the same classes in four dimensions: the class depends on
#' `x1` and `x2` only, and `x3` and `x4` are uniform noise, so a good
#' explanation should leave them unrestricted.
#'
#' @format `multitwo`: a data frame with 2000 rows and 3 columns:
#' \describe{
#'   \item{x1, x2}{Predictors, uniform on \[0, 1\].}
#'   \item{class}{Factor with levels `"A"` and `"B"`.}
#' }
#' @source Simulated; see `data-raw/multitwo.R` in the package sources.
#' @examples
#' head(multitwo)
#' table(multitwo$class)
"multitwo"

#' @rdname multitwo
#' @format `multitwo4`: a data frame with 4000 rows and 5 columns, `x1` to
#'   `x4` uniform on \[0, 1\] and the factor `class`.
"multitwo4"

#' Two classes with a combination of decision boundaries
#'
#' A two-dimensional data set with two numeric predictors and a binary class.
#' The class is `"A"` when `x < -0.5` and `y < -0.3`, when
#' `-0.5 <= x < 0.4` and `y < 0.1 + 0.8 * x`, or when `x >= 0.4`, except
#' below the line `y = -1 + 0.8 * x`, which is class `"B"`. All other points
#' are class `"B"`.
#'
#' The same data set ships with the kumquat package; it is included here so
#' that the examples and vignettes of kultarr do not need kumquat.
#'
#' @format A tibble with 5,000 rows and 3 variables:
#' \describe{
#'   \item{x, y}{Predictors, uniform on \[-1, 1\].}
#'   \item{class}{Factor with levels `"A"` and `"B"`.}
#' }
#' @source Simulated; see `data-raw/d_multitwo.R` in the package sources.
#' @seealso [multitwo] for a version on the unit square with different
#'   boundaries.
#' @examples
#' head(d_multitwo)
#' table(d_multitwo$class)
"d_multitwo"
