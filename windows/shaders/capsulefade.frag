#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec4 fade; };
layout(binding=1) uniform sampler2D source;
void main(){
 float rightMask=1.0-smoothstep(fade.x,fade.y,qt_TexCoord0.x);
 float mask=mix(1.0,rightMask,clamp(fade.z,0.0,1.0));
 fragColor=texture(source,qt_TexCoord0)*mask*qt_Opacity;
}
