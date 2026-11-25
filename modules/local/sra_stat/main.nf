// Adds the run's spot count, base count and reads per spot, as the .sra itself records them,
// to meta.
process SRA_STAT {
    tag "$meta.id"
    label 'process_single'

    container 'community.wave.seqera.io/library/sra-tools_pigz:dd7a0b6dd85ec25a'

    input:
    tuple val(meta), path(sra)
    path ncbi_settings

    output:
    tuple val(meta), path(sra, includeInputs: true), env('SPOTS'), env('BASES'), env('NREADS'), emit: counts
    tuple val("${task.process}"), val('sratools'), eval("sra-stat --version 2>&1 | grep -Eo '[0-9]+(\\.[0-9]+)+'"), topic: versions, emit: versions_sratools

    script:
    """
    export NCBI_SETTINGS="\$PWD/${ncbi_settings}"
    # sra-stat writes the whole report, so it is read in full: stopping at the <Run line
    # closes the pipe under it, and pipefail then fails the task with SIGPIPE
    xml=\$(sra-stat --quick --xml ${sra})
    run=\$(echo "\$xml" | grep -m1 '<Run ')
    SPOTS=\$(echo "\$run" | sed -E 's/.* spot_count="([0-9]+)".*/\\1/')
    BASES=\$(echo "\$run" | sed -E 's/.* base_count="([0-9]+)".*/\\1/')
    # READ_LEN holds one length per read in the spot, so its first row counts the reads
    NREADS=\$(vdb-dump -R 1 -C READ_LEN ${sra} | sed -E 's/.*READ_LEN: *//' | tr ',' '\\n' | grep -c '[0-9]')
    """
}
