// SPDX-License-Identifier: GPL-3.0-only

using System;
using Silk.NET.OpenGLES;

namespace Ameko.DataModels.OpenGl;

public class Texture : IDisposable
{
    private readonly uint _handle;
    private readonly GL _gl;

    private uint _width;
    private uint _height;

    public Texture(GL gl, bool applySwizzle)
    {
        _gl = gl;
        _handle = _gl.GenTexture();
        Bind();
        SetTextureParams(applySwizzle);
    }

    /// <summary>
    /// Bind the texture
    /// </summary>
    /// <param name="slot">Texture slot to use</param>
    public void Bind(TextureUnit slot = TextureUnit.Texture0)
    {
        _gl.ActiveTexture(slot);
        _gl.BindTexture(TextureTarget.Texture2D, _handle);
    }

    /// <summary>
    /// Set the texture
    /// </summary>
    /// <param name="width">Width of the texture</param>
    /// <param name="height">Height of the texture</param>
    /// <param name="data">Pixels</param>
    public unsafe void SetTexture(uint width, uint height, byte* data)
    {
        _gl.PixelStore(PixelStoreParameter.UnpackAlignment, 4);
        _gl.PixelStore(PixelStoreParameter.UnpackRowLength, 0);

        if (_width != width || _height != height)
        {
            _gl.TexImage2D(
                GLEnum.Texture2D,
                0,
                InternalFormat.Rgba,
                width,
                height,
                0,
                PixelFormat.Rgba,
                PixelType.UnsignedByte,
                null
            );

            _width = width;
            _height = height;
        }

        _gl.TexSubImage2D(
            GLEnum.Texture2D,
            0,
            0,
            0,
            width,
            height,
            PixelFormat.Rgba,
            PixelType.UnsignedByte,
            data
        );
    }

    /// <summary>
    /// Set the texture
    /// </summary>
    /// <param name="width">Width of the texture</param>
    /// <param name="height">Height of the texture</param>
    /// <param name="data">Pixels</param>
    public unsafe void SetTexture(uint width, uint height, Span<byte> data)
    {
        _gl.PixelStore(PixelStoreParameter.UnpackAlignment, 4);
        _gl.PixelStore(PixelStoreParameter.UnpackRowLength, 0);

        fixed (byte* ptr = data)
        {
            if (_width != width || _height != height)
            {
                _gl.TexImage2D(
                    GLEnum.Texture2D,
                    0,
                    InternalFormat.Rgba,
                    width,
                    height,
                    0,
                    PixelFormat.Rgba,
                    PixelType.UnsignedByte,
                    null
                );

                _width = width;
                _height = height;
            }

            _gl.TexSubImage2D(
                GLEnum.Texture2D,
                0,
                0,
                0,
                width,
                height,
                PixelFormat.Rgba,
                PixelType.UnsignedByte,
                ptr
            );
        }
    }

    /// <summary>
    /// Set a single-channel, 8-bit texture
    /// </summary>
    /// <param name="textureWidth">Width of the texture</param>
    /// <param name="textureHeight">Height of the texture</param>
    /// <param name="uploadWidth">Width of the portion of the texture to actually upload</param>
    /// <param name="uploadHeight">Height of the portion of the texture to actually upload</param>
    /// <param name="pitch">Pitch of the texture</param>
    /// <param name="data">Pixels</param>
    public unsafe void SetTextureR8(
        uint textureWidth,
        uint textureHeight,
        uint uploadWidth,
        uint uploadHeight,
        uint pitch,
        byte* data
    )
    {
        if (uploadWidth == 0 || uploadHeight == 0)
            return;

        if (uploadWidth > textureWidth || uploadHeight > textureHeight || pitch < uploadWidth)
            throw new ArgumentException("Invalid texture dimensions");

        _gl.PixelStore(PixelStoreParameter.UnpackAlignment, 1);
        _gl.PixelStore(PixelStoreParameter.UnpackRowLength, (int)pitch);

        try
        {
            if (_width != textureWidth || _height != textureHeight)
            {
                _gl.TexImage2D(
                    GLEnum.Texture2D,
                    0,
                    InternalFormat.R8,
                    textureWidth,
                    textureHeight,
                    0,
                    PixelFormat.Red,
                    PixelType.UnsignedByte,
                    null
                );

                _width = textureWidth;
                _height = textureHeight;
            }

            _gl.TexSubImage2D(
                GLEnum.Texture2D,
                0,
                0,
                0,
                uploadWidth,
                uploadHeight,
                PixelFormat.Red,
                PixelType.UnsignedByte,
                data
            );
        }
        finally
        {
            // Restore the unpack state
            _gl.PixelStore(PixelStoreParameter.UnpackRowLength, 0);
            _gl.PixelStore(PixelStoreParameter.UnpackAlignment, 4);
        }
    }

    private void SetTextureParams(bool applySwizzle)
    {
        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureMinFilter,
            (int)TextureMinFilter.Linear
        );
        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureMagFilter,
            (int)TextureMagFilter.Linear
        );

        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureWrapS,
            (int)TextureWrapMode.ClampToEdge
        );
        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureWrapT,
            (int)TextureWrapMode.ClampToEdge
        );

        if (!applySwizzle)
            return;

        // Swizzle B and R to get BGRA8888
        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureSwizzleR,
            (int)GLEnum.Blue
        );
        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureSwizzleG,
            (int)GLEnum.Green
        );
        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureSwizzleB,
            (int)GLEnum.Red
        );
        _gl.TexParameter(
            TextureTarget.Texture2D,
            TextureParameterName.TextureSwizzleA,
            (int)GLEnum.Alpha
        );
    }

    /// <inheritdoc />
    public void Dispose()
    {
        Dispose(true);
        GC.SuppressFinalize(this);
    }

    protected virtual void Dispose(bool disposing)
    {
        if (disposing)
        {
            _gl.DeleteTexture(_handle);
        }
    }
}
