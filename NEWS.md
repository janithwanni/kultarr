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
