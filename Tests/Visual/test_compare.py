import tempfile, unittest
from pathlib import Path
from PIL import Image,ImageDraw
from visual import compare

class PixelTests(unittest.TestCase):
    def test_pixel_regression(self):
        with tempfile.TemporaryDirectory() as tmp:
            a,b,delta=[Path(tmp)/f"{key}.png" for key in ('reference','actual','delta')]
            sample=Image.new('RGB',(400,300),'#1b1c22')
            sample.save(a)
            self.assertEqual(compare(a,b,delta),'Missing capture')
            self.assertEqual(compare(b,a,delta),'New state')
            sample.save(b)
            self.assertFalse(compare(a,b,delta))
            ImageDraw.Draw(sample).rectangle((7,13,20,26),fill='#bbb3ff')
            sample.save(b)
            self.assertIn('196 changed pixels',compare(a,b,delta))
            with Image.open(delta) as diff:
                self.assertEqual(diff.getpixel((8,14)),(255,82,128))
            sample.crop((1,1,400,300)).save(b)
            self.assertEqual(compare(a,b,delta),'Dimensions changed')
if __name__=='__main__':unittest.main()
