#!/bin/bash
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -c 8
#SBATCH --mem=100gb
#SBATCH -t 24:00:00
#SBATCH --account=remucald
#SBATCH --mail-type=BEGIN,END

set -e


# run BWA v0.7.17 on all samples 
module load bwa/0.7.17
SAMDIR=/home/remucald/shared/software/samtools1.21/bin/samtools


# location of fastq files 
OUTPUT_DIR=$1 # topdir of output
TRIMMED_FQ_DIR="${OUTPUT_DIR}/trimmed_fastqs"


# make list of sample names
cd ${TRIMMED_FQ_DIR}
fq_files=($(find . -maxdepth 1 -type f -name "*.trim.fastq" -printf "%f\n"))

# get sample using slurm array id
sample_file="${fq_files[${SLURM_ARRAY_TASK_ID}]}"
echo "running on $sample_file"

cd ${OUTPUT_DIR}

mkdir -p "bams"
cd bams

# check if its already done this step
if [ -f "${sample_file/.trim.fastq/.bam}.DONE" ]; then
    echo "already mapped to bam, continuing..."
    exit 0
fi

bwa mem -t 8 /home/remucald/shared/will7745/reference/canadensis.fasta ${TRIMMED_FQ_DIR}/${sample_file} | \
            ${SAMDIR} view -b -h | \
            ${SAMDIR} sort -o ${sample_file/.trim.fastq/.bam} -O bam -@ 8 -T temp /dev/stdin
            
echo "mapping complete, creating .DONE file..."

touch "${sample_file/.trim.fastq/.bam}.DONE"

