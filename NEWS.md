# kultarr 2.1.0

## Bug fixes

* `make_anchors()` no longer uses the middle quantile as a bound when floating-point error moves it slightly away from the instance. Such a cutpoint gave a box of zero width on one side and an extra candidate for that bound, so the two sides of a predictor could have different numbers of candidates. Cutpoints within a relative tolerance of `sqrt(.Machine$double.eps)` of the instance are now ignored.

## Data

* New simulated data sets `multitwo` (two predictors) and `multitwo4` (the same classes with two added noise predictors), with several decision boundaries of different kinds, for examples and testing.
* `d_multitwo`, previously taken from kumquat, is now included in kultarr, so kumquat is no longer a suggested dependency.

## Inspecting anchors

* `make_anchors()` now returns a `kultarr_anchors` object. It is still a list, with three new elements: `cutpoints` (every candidate cutpoint and whether pruning kept it), `target` (the model's prediction at each instance) and `settings` (the arguments used).
* Printing a result shows each anchor as a rule, such as `IF 0.47 < x1 < 0.81 AND 0.34 < x2 < 0.57 THEN predict A`, with its precision, coverage and reward. `summary()` gives the same per anchor as a tibble.
* New `anchor_table()` gives one row per anchor and feature, with the bounds, the neighbourhood, the instance, the importance and whether the feature is restricted.
* New `as_rule()` turns an anchor into an `anchors` rule of `predicate` objects, and `evaluate_anchor()` computes its precision and coverage on any data set.
* New `anchor_cutpoints()` lists the candidate cutpoints of each anchor, and `anchor_history()` decodes the `node_tag` of every box the search scored into its bounds.
* New `anchor_sweep()` builds anchors over a grid of settings, such as radius and number of bins.
* `precision()` now names the share of each class.

## Visualizing anchors

* `explore_anchor()` now keeps the distinctions of `animate_anchor()` in the `detourr` widget, which draws every point with the same size and opacity and ignores the alpha channel of colours. Faded and hollow points are shown as lighter tints (new argument `hollow_alpha`), and the boxes and the point of interest are drawn on top. Faded points were previously drawn black.
* New `vis_history()` plots the precision and coverage of every box the search scored, with lines of equal reward, the chosen anchor and, with `tau`, the box the original anchors objective would choose. For two features it adds a panel with the chosen box, and `interactive = TRUE` links the panels with ggiraph.
* New `vis_cutpoints()` draws the candidate cutpoints of each bound, which of them pruning dropped and which were chosen, over the share of perturbations agreeing with the prediction in each slab.
* New `vis_rule_check()` draws an anchor over a data set with its coverage and precision there.
* New `vis_anchor_pairs()` draws an anchor in a scatterplot matrix of every pair of features. With `highlight = TRUE` it draws the points that satisfy the anchor on all of its features in full colour and fades the rest, so the anchor shows as the same points in every panel.
* New `vis_importance()` draws anchor-based importances as bars for one anchor or a heatmap for several.
* New `vis_sweep()` draws the anchors of an `anchor_sweep()` in a grid of panels.
* `vis_anchor()` now colours classes with `kultarr_palette()`, which stays readable with the common colour vision deficiencies, in place of the default ggplot2 hues. With more than six classes it uses a viridis scale.
* New layers `geom_anchor()`, `geom_neighbourhood()` and `geom_instance()` add an anchor, its neighbourhood and its instance to any ggplot, and `kultarr_palette()`, `scale_colour_kultarr()` and `scale_fill_kultarr()` give the class colours used by the package.

## Documentation

* The Title and Description now follow the accompanying paper.

# kultarr 2.0.0

First CRAN release.

## Improvements

* Changed underlying algorithm to a breadth-first search algorithm.
* Each box is now scored from precomputed count tables, using one model call per instance, so the search is much faster and larger `n_bins` values are practical. The anchors found are unchanged.
* New `prune` argument to `make_anchors()` (default `TRUE`) drops cutpoints that can never give the best box. This never changes the best reward.
* New `search` argument to `make_anchors()`: `"refine"` (coarse to fine) and `"coordinate"` (coordinate ascent) are deterministic alternatives to the default `"exhaustive"` search for fine cutpoints or many columns.
* `make_anchors()` now also returns the explained instances in `instance`, so that plots can show the point of interest.
* `vis_anchor()` now works for any number of features. It draws the anchor, the neighbourhood its perturbations were drawn from, and the perturbations coloured by prediction with those outside the anchor faded, so that its precision is visible. With more than two features the anchor is projected onto a plane chosen by `basis`, with an axis glyph. The `edges = "corner"` option only draws the edges at the vertex closest to the point of interest.
* `rule_rect_layers()` gains `cols`, draws one rectangle per anchor and has no fill by default so that points inside stay visible.
* New `anchor_importance()` gives the feature importance implied by the side lengths of each anchor, `anchor_perturbs()` marks the perturbations inside each anchor and `anchor_basis()` chooses a projection to view an anchor.
* New `make_anchor_tour()` builds a tour of an anchor, its neighbourhood, the point of interest and the perturbations from a `make_anchors()` result, scaled so the neighbourhood is the unit hypercube. `bounding_box()` gains `edges = "corner"`.
* `animate_anchor()` gains `display = "slice"` for a slice tour through the point of interest, and the new `explore_anchor()` shows a tour as an interactive `detourr` widget.

## Bug fixes

* `anchor_tour()` now joins the edges of the second and later boxes to the right vertices. Before, they were offset by the number of edges of the previous box only, which drew wrong edges for more than two features or more than two boxes.
* The length checks on the colours, shapes and sizes in `bounding_box()` and `anchor_tour()` never failed. They now do.
* `bounding_box()` no longer builds a wrong box from a table holding several anchors, and no longer depends on the lower bound coming first.
* `make_anchors()` labelled instances by column instead of by row when `instance_lbls` was not given, which gave `NA` ids when there were more instances than columns.
* Precision is now computed against the instance's predicted label. Before, the class was looked up by position in `levels(class_col)`, which failed for character columns and for models whose factor levels were in a different order.

# kultarr 0.1.0

## Improvements

* Added functions to create anchors
* Added functions to visualize anchors using tourr package
