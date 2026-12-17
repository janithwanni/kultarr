# Simulated data sets multitwo and multitwo4, used in the examples and the
# accompanying article. Run from the package root to regenerate data/.

# Class "A" holds a bottom left block, the region below an oblique line for
# 0.25 <= x1 < 0.7, and everything with x1 >= 0.7, except a wedge at the
# bottom right below a second oblique line, which is class "B".
multitwo_class <- function(x1, x2) {
  a <- (x1 < 0.25 & x2 < 0.35) |
    (x1 >= 0.25 & x1 < 0.7 & x2 < 0.15 + 0.8 * x1) |
    x1 >= 0.7
  a <- a & !(x2 < 0.8 * x1 - 0.4)
  factor(ifelse(a, "A", "B"), levels = c("A", "B"))
}

set.seed(2026)
multitwo <- data.frame(x1 = stats::runif(2000), x2 = stats::runif(2000))
multitwo$class <- multitwo_class(multitwo$x1, multitwo$x2)

set.seed(2026)
multitwo4 <- as.data.frame(matrix(
  stats::runif(4 * 4000),
  ncol = 4,
  dimnames = list(NULL, paste0("x", 1:4))
))
multitwo4$class <- multitwo_class(multitwo4$x1, multitwo4$x2)

save(multitwo, file = "data/multitwo.rda", compress = "xz")
save(multitwo4, file = "data/multitwo4.rda", compress = "xz")
