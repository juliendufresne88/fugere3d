#ifndef BF_LINUX_GL_H
#define BF_LINUX_GL_H

#include <SDL.h>
#include <SDL_opengl.h>

/* Charge les fonctions OpenGL 3.3 via SDL. 1 = ok. */
int bf_gl_load(void);

extern PFNGLCREATESHADERPROC bf_glCreateShader;
extern PFNGLSHADERSOURCEPROC bf_glShaderSource;
extern PFNGLCOMPILESHADERPROC bf_glCompileShader;
extern PFNGLGETSHADERIVPROC bf_glGetShaderiv;
extern PFNGLGETSHADERINFOLOGPROC bf_glGetShaderInfoLog;
extern PFNGLCREATEPROGRAMPROC bf_glCreateProgram;
extern PFNGLATTACHSHADERPROC bf_glAttachShader;
extern PFNGLLINKPROGRAMPROC bf_glLinkProgram;
extern PFNGLGETPROGRAMIVPROC bf_glGetProgramiv;
extern PFNGLGETPROGRAMINFOLOGPROC bf_glGetProgramInfoLog;
extern PFNGLUSEPROGRAMPROC bf_glUseProgram;
extern PFNGLGETUNIFORMLOCATIONPROC bf_glGetUniformLocation;
extern PFNGLUNIFORMMATRIX4FVPROC bf_glUniformMatrix4fv;
extern PFNGLUNIFORM4FVPROC bf_glUniform4fv;
extern PFNGLUNIFORM1IPROC bf_glUniform1i;
extern PFNGLUNIFORM2FPROC bf_glUniform2f;
extern PFNGLGENVERTEXARRAYSPROC bf_glGenVertexArrays;
extern PFNGLBINDVERTEXARRAYPROC bf_glBindVertexArray;
extern PFNGLGENBUFFERSPROC bf_glGenBuffers;
extern PFNGLBINDBUFFERPROC bf_glBindBuffer;
extern PFNGLBUFFERDATAPROC bf_glBufferData;
extern PFNGLBUFFERSUBDATAPROC bf_glBufferSubData;
extern PFNGLVERTEXATTRIBPOINTERPROC bf_glVertexAttribPointer;
extern PFNGLENABLEVERTEXATTRIBARRAYPROC bf_glEnableVertexAttribArray;
extern PFNGLDELETEBUFFERSPROC bf_glDeleteBuffers;
extern PFNGLDELETEVERTEXARRAYSPROC bf_glDeleteVertexArrays;
extern PFNGLDELETEPROGRAMPROC bf_glDeleteProgram;
extern PFNGLDELETESHADERPROC bf_glDeleteShader;
extern PFNGLACTIVETEXTUREPROC bf_glActiveTexture;

void bf_glViewport(GLint x, GLint y, GLsizei w, GLsizei h);
void bf_glClearColor(GLfloat r, GLfloat g, GLfloat b, GLfloat a);
void bf_glClear(GLbitfield mask);
void bf_glEnable(GLenum cap);
void bf_glDisable(GLenum cap);
void bf_glDepthMask(GLboolean flag);
void bf_glDepthFunc(GLenum func);
void bf_glBlendFunc(GLenum s, GLenum d);
void bf_glCullFace(GLenum mode);
void bf_glFrontFace(GLenum mode);
void bf_glDrawArrays(GLenum mode, GLint first, GLsizei count);
void bf_glGenTextures(GLsizei n, GLuint *t);
void bf_glBindTexture(GLenum target, GLuint tex);
void bf_glTexImage2D(GLenum target, GLint level, GLint internal, GLsizei w, GLsizei h,
                     GLint border, GLenum format, GLenum type, const void *pixels);
void bf_glTexParameteri(GLenum target, GLenum pname, GLint param);
void bf_glPixelStorei(GLenum pname, GLint param);
void bf_glDeleteTextures(GLsizei n, const GLuint *t);
void bf_glReadPixels(GLint x, GLint y, GLsizei w, GLsizei h, GLenum format, GLenum type, void *pixels);
const GLubyte *bf_glGetString(GLenum name);

#endif
