## Resubmission

This is a resubmission. The previous submission was rejected because the
package tarball was too large (13.5 MB). In this version I have:

* Reduced the tarball size to 1.8 MB by excluding the pkgdown-only articles and the README animation from the build. The
  README now loads the animation from GitHub.
* Replaced `\dontrun{}` with `\donttest{}` in the examples, guarded by
  `requireNamespace()` for the suggested packages they need.
* Added `\value` sections and examples to all exported functions.
* Made sure functions no longer change the user's `options()`.

## R CMD check results

`R CMD check --as-cran --run-donttest` on macOS (aarch64), R 4.6.0:

0 errors | 0 warnings | 1 note

* This is a new submission.

## win-builder (R-devel)

0 errors | 0 warnings | 1 note

* checking CRAN incoming feasibility ... NOTE
  Maintainer: 'Janith Wanniarachchi <janithcwanni@gmail.com>'

  New submission

  Possibly misspelled words in DESCRIPTION:
    Ribeiro (8:5)
    al (8:16)
    et (8:13)

  This is a new submission. The flagged words are not misspellings:
  "Ribeiro et al." is the citation of the reference describing the
  Anchors method (Ribeiro, Singh and Guestrin, 2018).

## R-hub

Check https://github.com/janithwanni/kultarr/actions/runs/41937297597/ for results
