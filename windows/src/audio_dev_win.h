#ifndef BF_WIN_AUDIO_DEV_H
#define BF_WIN_AUDIO_DEV_H

/* 1 si un périphérique de sortie Windows est présent.
   0 = aucun endpoint : ne pas appeler CreateMasteringVoice
   (Wine 9 plante dans xaudio2_9.dll au lieu de renvoyer une erreur). */
int bf_win_audio_output_present(void);

#endif
