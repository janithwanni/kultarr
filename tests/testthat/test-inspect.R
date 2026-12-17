inspect_fixture <- function(prune = TRUE, n_bins = 6) {
  set.seed(145)
  d <- data.frame(x1 = runif(200), x2 = runif(200), x3 = runif(200))
  model_func <- function(data) {
    factor(ifelse(data$x2 > 0.15 + 0.8 * data$x1, "B", "A"), c("A", "B"))
  }
  d$cls <- model_func(d)
  inst <- data.frame(x1 = c(0.6, 0.3), x2 = c(0.55, 0.2), x3 = c(0.5, 0.5))
  res <- make_anchors(
    dataset = d,
    cols = c("x1", "x2", "x3"),
    instance = inst,
    model_func = model_func,
    class_col = "cls",
    n_bins = n_bins,
    perturb_distance = 0.2,
    perturb_step = 0.04,
    prune = prune
  )
  list(data = d, model_func = model_func, result = res, instance = inst)
}

describe("make_anchors result", {
  fx <- inspect_fixture()
  it("should be a kultarr_anchors object storing settings and targets", {
    expect_s3_class(fx$result, "kultarr_anchors")
    expect_equal(fx$result$settings$n_bins, 6)
    expect_equal(fx$result$settings$search, "exhaustive")
    expect_equal(fx$result$target$target, c("A", "A"))
  })
  it("should print one rule per anchor", {
    out <- capture.output(print(fx$result))
    expect_match(out[1], "2 anchors on x1, x2, x3")
    expect_equal(sum(grepl("THEN predict A", out)), 2)
    expect_match(out, "x3 unrestricted", all = FALSE)
  })
  it("should summarise each anchor", {
    s <- summary(fx$result)
    expect_equal(nrow(s), 2)
    expect_equal(s$prec, fx$result$final_anchor$prec[c(1, 3)])
    expect_equal(s$n_boxes, as.vector(table(fx$result$reward_history$id)))
  })
})

describe("anchor_table", {
  fx <- inspect_fixture()
  tbl <- anchor_table(fx$result)
  it("should have one row per anchor and feature", {
    expect_equal(nrow(tbl), 6)
    expect_equal(tbl$x0, c(0.6, 0.55, 0.5, 0.3, 0.2, 0.5))
  })
  it("should agree with anchor_importance()", {
    expect_equal(tbl$importance, anchor_importance(fx$result)$importance)
  })
  it("should leave the redundant feature unrestricted", {
    expect_false(any(tbl$restricted[tbl$feature == "x3"]))
    expect_true(all(tbl$lower < tbl$x0 & tbl$x0 < tbl$upper))
  })
})

describe("as_rule and evaluate_anchor", {
  fx <- inspect_fixture()
  it("should cover the same perturbations as anchor_perturbs()", {
    rule <- as_rule(fx$result, id = 1)
    expect_true(S7::S7_inherits(rule, anchors))
    p <- anchor_perturbs(fx$result, id = 1)
    expect_equal(satisfies(rule, p), p$inside)
  })
  it("should return a named list for several anchors", {
    rules <- as_rule(fx$result)
    expect_named(rules, c("1", "2"))
    expect_length(as_rule(fx$result, id = 1, restricted_only = TRUE)@predicates, 4)
  })
  it("should reproduce precision and coverage on the perturbations", {
    for (i in 1:2) {
      p <- fx$result$perturbs[fx$result$perturbs$id == i, c("x1", "x2", "x3")]
      ev <- evaluate_anchor(fx$result, p, fx$model_func, id = i)
      a <- fx$result$final_anchor[fx$result$final_anchor$id == i, ][1, ]
      expect_equal(ev$coverage, a$cover)
      expect_equal(ev$precision, a$prec)
    }
  })
  it("should give NA precision when nothing is covered", {
    far <- data.frame(x1 = 5, x2 = 5, x3 = 5)
    ev <- evaluate_anchor(fx$result, far, fx$model_func, id = 1)
    expect_equal(ev$n_covered, 0)
    expect_true(is.na(ev$precision))
  })
})

describe("anchor_cutpoints", {
  it("should keep every cutpoint without pruning", {
    fx <- inspect_fixture(prune = FALSE)
    cp <- anchor_cutpoints(fx$result)
    expect_true(all(cp$kept))
    expect_equal(cp$index, cp$rank)
  })
  it("should mark the cutpoints dropped by pruning", {
    fx <- inspect_fixture(prune = TRUE, n_bins = 10)
    cp <- anchor_cutpoints(fx$result, id = 1)
    expect_true(any(!cp$kept))
    expect_true(all(is.na(cp$index[!cp$kept])))
    lower <- cp[cp$side == "lower", ]
    expect_true(all(lower$value < 0.6 | lower$feature != "x1"))
  })
  it("should explain results without stored cutpoints", {
    fx <- inspect_fixture()
    old <- unclass(fx$result)
    old$cutpoints <- NULL
    expect_error(anchor_cutpoints(old), "later than 2.0.0")
  })
})

describe("anchor_history", {
  fx <- inspect_fixture(n_bins = 6)
  h <- anchor_history(fx$result)
  it("should decode every node into box bounds", {
    expect_equal(nrow(h), nrow(fx$result$reward_history))
    expect_false(anyNA(h[, c("x1_lower", "x1_upper", "x3_lower", "x3_upper")]))
  })
  it("should give boxes whose coverage matches the stored coverage", {
    set.seed(1)
    h1 <- h[h$id == 1, ]
    p <- fx$result$perturbs[fx$result$perturbs$id == 1, ]
    for (r in sample(nrow(h1), 10)) {
      inside <- p$x1 > h1$x1_lower[r] & p$x1 < h1$x1_upper[r] &
        p$x2 > h1$x2_lower[r] & p$x2 < h1$x2_upper[r] &
        p$x3 > h1$x3_lower[r] & p$x3 < h1$x3_upper[r]
      expect_equal(mean(inside), h1$cover[r])
    }
  })
  it("should mark the chosen box once per anchor", {
    expect_equal(as.vector(tapply(h$chosen, h$id, sum)), c(1, 1))
    chosen <- h[h$chosen, ]
    expect_equal(chosen$reward, fx$result$final_anchor$reward[c(1, 3)])
  })
})

describe("anchor_sweep", {
  set.seed(145)
  d <- data.frame(x = runif(50), y = runif(50))
  model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
  d$cls <- model_func(d)
  grid <- expand.grid(perturb_distance = c(0.1, 0.2), n_bins = c(4, 8))
  it("should return one row per setting with the bounds", {
    sw <- anchor_sweep(d, c("x", "y"), data.frame(x = 0.6, y = 0.6),
                       model_func, "cls", grid, perturb_step = 0.02)
    expect_equal(nrow(sw), 4)
    expect_equal(sw$n_bins, grid$n_bins)
    expect_equal(nrow(sw$bounds[[1]]), 2)
    single <- make_anchors(d, c("x", "y"), data.frame(x = 0.6, y = 0.6),
                           model_func, "cls", n_bins = 8,
                           perturb_distance = 0.2, perturb_step = 0.02)
    expect_equal(sw$reward[4], single$final_anchor$reward[1])
  })
  it("should reject columns that are not arguments", {
    expect_error(
      anchor_sweep(d, c("x", "y"), d[1, c("x", "y")], model_func, "cls",
                   data.frame(radius = 0.1)),
      "radius"
    )
    expect_error(
      anchor_sweep(d, c("x", "y"), d[1, c("x", "y")], model_func, "cls",
                   grid, n_bins = 4),
      "n_bins"
    )
  })
})

describe("precision", {
  it("should name the share of each class", {
    rule <- anchors(c(predicate("x", `<`, 0.8)))
    s <- data.frame(x = c(0.1, 0.3, 0.5, 0.7, 0.9))
    model <- function(data) ifelse(data$x > 0.5, "pos", "neg")
    expect_equal(precision(rule, model, s), c(neg = 0.75, pos = 0.25))
  })
})
