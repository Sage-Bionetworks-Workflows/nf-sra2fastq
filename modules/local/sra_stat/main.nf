// Adds the run's spot and base counts, as the .sra itself records them, to meta.
process SRA_STAT {
    tag "$meta.id"
    label 'process_single'

    container 'community.wave.seqera.io/library/sra-tools_pigz:dd7a0b6dd85ec25a'

    input:
    tuple val(meta), path(sra)
    path ncbi_settings

    output:
    tuple val(meta), path(sra, includeInputs: true), env('SPOTS'), env('BASES'), emit: counts
    tuple val("${task.process}"), val('sratools'), eval("sra-stat --version 2>&1 | grep -Eo '[0-9]+(\\.[0-9]+)+'"), topic: versions, emit: versions_sratools

    script:
    """
    export NCBI_SETTINGS="\$PWD/${ncbi_settings}"
    run=\$(sra-stat --quick --xml ${sra} | grep -m1 '<Run ')
    SPOTS=\$(echo "\$run" | sed -E 's/.* spot_count="([0-9]+)".*/\\1/')
    BASES=\$(echo "\$run" | sed -E 's/.* base_count="([0-9]+)".*/\\1/')
    """
}
