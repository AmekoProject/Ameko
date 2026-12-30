// Version header will be injected by the shader loader based on the OpenGL version provided by the platform.
#ifdef GL_ES
precision highp float;
precision highp int;
#endif

in vec2 texCoord;
out vec4 outputColor;

uniform sampler2D texture0;
uniform sampler2D texture1;

uniform int uPass;
uniform vec4 uColor;

void main()
{
    // Pass 0: Render the video.
    if (uPass == 0)
    {
        outputColor = texture(texture0, texCoord);
        return;
    }

    // Pass 1: Render a subtitle region.
    float coverage = texture(texture1, texCoord).r;

    float alpha = coverage * uColor.a;

    outputColor = vec4(uColor.rgb, alpha);
}