// Fails the run unless each FASTQ holds meta.spots reads and the two together meta.bases
// bases. Writes one manifest row per FASTQ with its MD5 and size.
process FASTQ_CHECK {
    tag "$meta.id"
    label 'process_single'

    container 'community.wave.seqera.io/library/sra-tools_pigz:dd7a0b6dd85ec25a'

    input:
    tuple val(meta), path(reads)

    output:
    tuple val(meta), path(reads, includeInputs: true), emit: reads
    path "${meta.id}.csv", emit: manifest
    tuple val("${task.process}"), val('pigz'), eval("pigz --version 2>&1 | sed 's/pigz //'"), topic: versions, emit: versions_pigz

    script:
    """
    echo "Run,Read,Filename,Checksum,Size" > ${meta.id}.csv
    bases=0
    for read in 1 2; do
        f=${meta.id}_\${read}.fastq.gz
        read n b < <(pigz -dc "\$f" | awk 'NR % 4 == 2 { n++; b += length(\$0) } END { printf "%.0f %.0f\\n", n, b }')
        if [ "\$n" != "${meta.spots}" ]; then
            echo "\$f has \$n reads; the .sra has ${meta.spots} spots" >&2
            exit 1
        fi
        bases=\$((bases + b))
        echo "${meta.id},\$read,\$f,\$(md5sum "\$f" | cut -d' ' -f1),\$(stat -L -c %s "\$f")" >> ${meta.id}.csv
    done
    if [ "\$bases" != "${meta.bases}" ]; then
        echo "${meta.id}'s FASTQs hold \$bases bases; the .sra has ${meta.bases}" >&2
        exit 1
    fi
    """
}
