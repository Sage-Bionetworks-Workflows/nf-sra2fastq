# Sage-Bionetworks-Workflows/nf-sra2fastq: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0dev - [unreleased]

Initial release of Sage-Bionetworks-Workflows/nf-sra2fastq, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- Per run: `vdb-validate` on the `.sra`, `sra-stat` for its spot and base counts, `vdb-dump` for the number of reads in its spots, nf-core's `sratools/fasterqdump` module (`--split-files --include-technical`, then `pigz`), and a check that the run produced one complete FASTQ per read in the spot, holding those counts, before they are published.
- `manifest/fastq.csv`: run, read, published file name, mean read length, MD5 and size of each FASTQ.
- Optional `library`, `lane` and `reads` samplesheet columns, which publish a run under 10x's filenames (`<library>_S1_L00<lane>_<read>_001.fastq.gz`) for Cell Ranger and Cell Ranger ARC. The reads are identified from the run's read layout, and a layout that does not resolve stops the run.
- `test_tenx` profile, publishing `SRR40750640` under 10x filenames.
- `test` profile on `SRR24445617` (12 MB, two reads), `SRR40750640` (2.8 MB, 10x run with I1, R1 and R2) and `SRR41963598` (350 KB, one read) and `test_full` profile on `SRR22257131` (3.3 GB), all from SRA's public bucket.

### `Fixed`

### `Dependencies`

### `Deprecated`
