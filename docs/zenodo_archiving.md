# Archiving and citing Labzo

The first indexed release, [pH Lens 1.0.1 (build 6)](https://doi.org/10.5281/zenodo.25131139), retains its original name and DOI. [Labzo 1.1.0 (build 7)](https://doi.org/10.5281/zenodo.25490865) is a separate archived version. [Labzo 1.2.0 (build 8)](https://doi.org/10.5281/zenodo.25586759) archives the source for [the build 8 release](https://github.com/rithvick18/Labzo/releases/tag/v1.2.0-build8). Before publishing a new build, confirm that Zenodo lists the renamed GitHub repository under the existing [concept DOI](https://doi.org/10.5281/zenodo.25131138). Verify the same concept DOI after archival.

## Release workflow

The maintainer has enabled automatic archival for `rithvick18/Labzo`. The approval unit is one reviewed source commit plus its two signed APKs and checksum manifest. Verify the actual study version separately from lab or device records.

1. Complete the checks in [release engineering](release.md). Record the full commit, tag, binary hashes and certificate. Keep the GitHub release unpublished until the maintainer explicitly approves publication.
2. After approval, push the reviewed commit and create the agreed new tag at that exact commit. Confirm the remote tag resolves to it. Wait for the required checks. Attach the approved APKs and SHA256SUMS to a draft, verify their hashes, add the release notes, and publish once.
3. Open the repository entry in Zenodo's GitHub panel. Wait for processing and open the resulting record. Match the tag, version, creator, license and publication date to GitHub. Download and compare the archived source tree with the approved commit, including calibration and model hashes. Inspect the files listed on the record.
4. Retrieve both identifiers from the record and verify their DOI links resolve. Keep the README badge and the concept DOI in the `identifiers` list of `CITATION.cff` set to `10.5281/zenodo.25131138`. Add the release citation to the README and record its verified version DOI and publication date in the top-level `doi` and `date-released` fields of `CITATION.cff` on the default branch. List the version DOI first in `identifiers` so citation exporters that take the first DOI use this release. Verify the BibTeX export. Leave the archived tag at its original commit.

Zenodo supports the root CITATION.cff. A .zenodo.json would take precedence and is unnecessary here. The publication date is recorded on publication. For a failed deposit, inspect the Errors panel and seek a retry or support for the original release before considering another software version. [Zenodo metadata](https://help.zenodo.org/docs/vcs/describe-software/) and [release processing](https://help.zenodo.org/docs/vcs/archive-software/vcs-upload/)

## Preserving the signed installers

The automatic integration takes the GitHub source archive. Separately uploaded GitHub release assets require explicit verification and preservation. [Upstream release-asset issue](https://github.com/zenodo/zenodo/issues/1728)

Retain the exact distributed APKs, SHA256SUMS, tag source archive, full commit and signer fingerprint together. Download the files back from GitHub, verify both signatures and run `shasum -a 256 -c SHA256SUMS`. Inspect the Zenodo record's file list before claiming binary archival. If binaries are missing, use the record's available file-amendment process with maintainer approval, or prepare a separately authorized companion software deposit containing those files and link it to the source version DOI. Describe the two package IDs, build toolchain, source commit and binary hashes. Verify the deposited downloads. A README badge update requires no new release. [Zenodo file management](https://help.zenodo.org/docs/deposit/manage-files/)

## Existing and future releases

Enabling integration does not establish archival of an earlier release. For a historical version, first search Zenodo for its tag and commit. If absent and preservation is authorized, download that exact tag's source and original signed files and make a clearly identified historical deposit, recording its original publication date and linking the GitHub release. Preserve historical tags and release assets.

For each subsequent software release, increment the semantic version and build number, update CITATION.cff and the release notes, and remove the preceding release’s top-level `doi`, `date-released` and version-specific identifier from the new candidate. Update the citation message and retain the concept DOI. Repeat verification for the new commit and record. Cite the **version DOI** for reproducibility and the **concept DOI** when referring to the evolving project. Record the edition, build and calibration separately in methods. [Zenodo DOI versioning](https://support.zenodo.org/help/en-gb/1-upload-deposit/97-what-is-doi-versioning)
