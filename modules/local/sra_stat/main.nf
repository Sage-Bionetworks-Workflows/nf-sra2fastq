// Adds the run's spot count, base count and the length and type of each read in its spots,
// as the .sra itself records them, to meta.
process SRA_STAT {
    tag "$meta.id"
    label 'process_single'

    container 'community.wave.seqera.io/library/sra-tools_pigz:dd7a0b6dd85ec25a'

    input:
    tuple val(meta), path(sra)
    path ncbi_settings

    output:
    tuple val(meta), path(sra, includeInputs: true), env('SPOTS'), env('BASES'), env('READ_LENS'), env('READ_TYPES'), emit: counts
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
    # READ_LEN and READ_TYPE hold one entry per read in the spot, so the first row gives the
    # run's read layout: lengths as numbers, types as B (biological) or T (technical)
    row=\$(vdb-dump -R 1 -C READ_LEN,READ_TYPE ${sra})
    READ_LENS=\$(echo "\$row" | grep 'READ_LEN:' | sed -E 's/.*READ_LEN: *//' | tr -d ' ')
    READ_TYPES=\$(echo "\$row" | grep 'READ_TYPE:' | sed -E 's/.*READ_TYPE: *//' | tr -d ' ' | sed 's/SRA_READ_TYPE_BIOLOGICAL/B/g; s/SRA_READ_TYPE_TECHNICAL/T/g')
    """
}
