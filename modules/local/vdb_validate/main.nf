process VDB_VALIDATE {
    tag "$meta.id"
    label 'process_single'

    container 'community.wave.seqera.io/library/sra-tools_pigz:dd7a0b6dd85ec25a'

    input:
    tuple val(meta), path(sra)
    path ncbi_settings

    output:
    tuple val(meta), path(sra, includeInputs: true), emit: sra
    tuple val("${task.process}"), val('sratools'), eval("vdb-validate --version 2>&1 | grep -Eo '[0-9]+(\\.[0-9]+)+'"), topic: versions, emit: versions_sratools

    script:
    """
    export NCBI_SETTINGS="\$PWD/${ncbi_settings}"
    vdb-validate ${sra}
    """
}
