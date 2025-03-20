#!/bin/bash
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -c 24
#SBATCH -t 08:00:00
#SBATCH --account=remucald
#SBATCH --mail-type=BEGIN,END

set -e

module load perl/5.26.1
module load cutadapt/5.0

# location of fastq files 
INPUT_DIR=$1
OUTPUT_DIR=$2

# make list of sample names
cd $INPUT_DIR
fq_files=($(find . -maxdepth 1 -type f \( -name "*.fastq.gz" -o -name "*.fq.gz" \) -printf "%f\n"))

sample_file="${fq_files[${SLURM_ARRAY_TASK_ID}]}"
echo "running on $sample_file"

cd ${OUTPUT_DIR}

mkdir -p "trimmed_fastqs"
cd trimmed_fastqs

# check if its already done this step
if [ -f "${sample_file}_gbstrim.DONE" ]; then
    echo "already trimmed, continuing..."
    exit 0
fi

perl /home/remucald/shared/software/gbstrim.pl --enzyme1 BamHI --enzyme2 NsiI \
    --fastqfile ${INPUT_DIR}/${sample_file} \
    --read R1 \
    --outputfile ${OUTPUT_DIR}/trimmed_fastqs/${sample_file/fastq.gz/trim.fastq} \
    --verbose --threads 24 --minlength 50 --croplength 100
    
echo "gbs trimming completed, creating .DONE file..."

touch "${sample_file}_gbstrim.DONE"
