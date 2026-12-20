"""Generate eight synthetic 3 mm CT slices. No patient data."""
import json, sys, subprocess
from pathlib import Path
import numpy as np
import pydicom
root = Path(__file__).resolve().parents[2]
dest = Path(sys.argv[1])
folder = dest / 'DICOM'
subprocess.run([sys.executable, root/'tools/generate-ct-phantom-fixture.py',folder,
                '--slices','8','--size','128','--spacing','3','--patient-id','HARTIS-CALCIUM-QA'],check=True,stdout=subprocess.DEVNULL)
stack = []
for i,path in enumerate(sorted(folder.glob('*.dcm'))):
    ds = pydicom.dcmread(path)
    ds.PatientName = 'HARTIS^CALCIUM'
    ds.StudyDescription = 'Hartis Calcium - SYNTHETIC QA ONLY'
    ds.SeriesDescription = 'Calibration 3 mm - 8 slices - synthetic'
    ds.PixelSpacing = [.5,.5]
    ds.ImagePositionPatient = [-32,-32,i*3]
    ds.KVP = 120
    ds.RescaleType = 'HU'
    ds.RescaleIntercept = -1024
    hu = np.full((128,128),40,dtype=np.int16)
    hu[40:44,32:36] = 130
    hu[41,33] = [130,200,300,400,199,299,399,401][i]
    hu[80:82,80:82] = 450
    hu[8,8:11] = 900
    hu[18:21,10:16] = 129
    ds.PixelData = (hu+1024).astype('<u2').tobytes()
    ds.save_as(path,enforce_file_format=True)
    s = pydicom.dcmread(path)
    pixels = s.pixel_array.astype(float)*s.RescaleSlope+s.RescaleIntercept
    assert np.array_equal(hu,pixels)
    stack.append(dict(width=s.Columns,height=s.Rows,dx=s.PixelSpacing[1],dy=s.PixelSpacing[0],
                      origin=list(s.ImagePositionPatient),axes=list(s.ImageOrientationPatient),
                      hu=pixels.ravel().tolist(),thickness=s.SliceThickness))
(dest/'planes.json').write_text(json.dumps(stack))
