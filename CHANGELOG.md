# Sage-Bionetworks-Workflows/nf-sra2fastq: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v0.2.0 - 2026-12-02

### `Added`

- Infers read identities for dual-index 3' GEX runs, publishing the two index reads as `I1` and `I2` in the order the spot stores them. The samplesheet's `reads` column accepts `I2`.

## v0.1.0 - 2026-12-02

First release. Converts SRA `.sra` runs to gzipped FASTQs and verifies every run before publishing it.

ENA's prebuilt FASTQs drop technical reads; SRA's normalized runs keep them, and a 10x Multiome ATAC library is unusable without its 24 bp barcode read. That is the reason to convert rather than download.

### `Added`

- Reads each `.sra` wherever it is pointed: NCBI's `sra-pub-run-odp` Open Data bucket, a copy on your own bucket, or one staged out of Synapse with [nf-synapse](https://github.com/Sage-Bionetworks-Workflows/nf-synapse)'s SYNSTAGE. It never shells out to `prefetch`, so there is no SRA toolkit cache to configure and nothing is fetched outside the paths given to it.
- Converts any spot layout, one to four reads, with technical reads kept: `fasterq-dump --split-files --include-technical`, then `pigz`.
- Verifies every run and publishes none of a failing run's files. Per run: `vdb-validate` on the `.sra`, spot and base counts from `sra-stat`, the spot's read layout from `vdb-dump`, and a post-conversion check that the run produced one FASTQ per read, that each is a complete gzip stream holding the run's spots as reads, and that together they hold its bases.
- Publishes 10x libraries under Cell Ranger's filename convention, `<library>_S1_L00<lane>_<read>_001.fastq.gz`, from the optional `library`, `lane` and `reads` samplesheet columns. Read identities are inferred from read length where the samplesheet leaves them unset, and an ambiguous layout stops the pipeline rather than guess, because a mislabelled barcode read still reads as valid Cell Ranger input.
- Publishes `fastq/<sample>.fastq.gz` for single-read spots and `fastq/<sample>_<n>.fastq.gz` otherwise.
- `manifest/fastq.csv`: run, read, file name, mean read length, MD5 and size of each published FASTQ.
- `test` profile on `SRR24445617` (12 MB, two reads) and `SRR40750640` (2.8 MB, 10x run with I1, R1 and R2), and `test_full` profile on `SRR22257131` (3.3 GB), all from SRA's public bucket.
- CI runs the nf-test suite on every push to `main` and `dev` and on every pull request.
