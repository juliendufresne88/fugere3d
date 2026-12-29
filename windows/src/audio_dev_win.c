/* Sonde le périphérique de sortie avant XAudio2.
   Le repli de la PR #12 ne couvre que les HRESULT d'échec.
   Sans carte, Wine 9 déréférence NULL dans CreateMasteringVoice. */
#include "audio_dev_win.h"

#define WIN32_LEAN_AND_MEAN
#define COBJMACROS
#define CINTERFACE
#define INITGUID
#include <windows.h>
#include <mmdeviceapi.h>
#include <mmsystem.h>

int bf_win_audio_output_present(void) {
    IMMDeviceEnumerator *en = NULL;
    IMMDevice *dev = NULL;
    HRESULT hr;
    int com = 0;
    int ok = 0;

    hr = CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (SUCCEEDED(hr) || hr == S_FALSE) com = 1;

    hr = CoCreateInstance(&CLSID_MMDeviceEnumerator, NULL, CLSCTX_ALL,
                          &IID_IMMDeviceEnumerator, (void **)&en);
    if (SUCCEEDED(hr) && en) {
        hr = IMMDeviceEnumerator_GetDefaultAudioEndpoint(en, eRender, eConsole, &dev);
        if (SUCCEEDED(hr) && dev) ok = 1;
        if (dev) IMMDevice_Release(dev);
        IMMDeviceEnumerator_Release(en);
    }

    /* Repli WinMM si MMDevice n'est pas disponible. */
    if (!ok && waveOutGetNumDevs() > 0) ok = 1;

    if (com) CoUninitialize();
    return ok;
}
