#!/bin/bash
#SBATCH -N 1
#SBATCH --time=08:00:00
#SBATCH --ntasks=16
#SBATCH --mem=200g
#SBATCH --account=remucald
#SBATCH --mail-type=BEGIN,END

set -e

OUTPUT_DIR=$1
RADPATH=/home/remucald/shared/software/radpainter/bin

RAD_OUT=$OUTPUT_DIR/stacks/radpainter

cd $RAD_OUT

# check if the DONE file exists and exit if so
if [ -f radpainter.DONE ]; then
    echo "radpainter already completed, skipping ahead..."
    exit 0
fi


${RADPATH}/RADpainter paint populations.haps.newnames.radpainter

${RADPATH}/finestructure -x 100000 -y 100000 -z 1000 populations.haps.newnames_chunks.out populations.haps.newnames_chunks.mcmc.xml

${RADPATH}/finestructure -m T -x 10000 populations.haps.newnames_chunks.out populations.haps.newnames_chunks.mcmc.xml populations.haps.newnames_chunks.mcmcTree.xml

echo "radpainter step finishing, touching ${RAD_OUT}/radpainter.DONE"

touch radpainter.DONE