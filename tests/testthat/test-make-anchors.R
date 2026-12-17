describe("make_single_anchor", {
  # Arrange
  d <- data.frame(
    x = c(1, 1, 2, 2, 3, 3),
    y = c(2, 3, 1, 3, 1, 2),
    z = factor(c("U", "U", "D", "U", "D", "D"))
  )
  cols <- c("x", "y")
  instance <- d[1, ]
  model_func <- function(data) {
    return(factor(ifelse(data$x > data$y, "U", "D")))
  }
  class_col <- "z"

  # Act
  a <- make_single_anchor(
    dataset = d,
    cols = cols,
    instance = instance,
    model_func = model_func,
    class_col = class_col
  )
  it("should return a list containing the final anchor and the history", {
    # Assert
    expect_equal(
      names(a),
      c("final_anchor", "history", "perturbs", "perturb_bounds", "instance",
        "cutpoints", "target")
    )
    expect_s3_class(a$history, "data.frame")
    expect_s3_class(a$final_anchor, "tbl_df")
  })
  it("should give the correct final anchor", {})

  it("should work for a series of test cases", {
    # Arrange
    data <- data.frame(
      x = runif(50, -1, 1),
      y = runif(50, -1, 1)
    )
    data$cls <- factor(ifelse(data$x > data$y, "up", "down"))
    # Act

    # Assert
  })
})
