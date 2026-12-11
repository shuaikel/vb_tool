`display_p3.png` is a synthetic 64×64 Display P3 color patch generated locally
with CoreGraphics/ImageIO. It contains Apple's Display P3 ICC profile and no
external artwork. The color regression tests reuse its profile in larger images
so that Lottie's size-saving rule actually selects the converted WebP.
