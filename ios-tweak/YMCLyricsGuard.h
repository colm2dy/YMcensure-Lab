#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <string.h>
#define YMC_LYRICS_MAX_BYTES (256u * 1024u)
static inline unsigned char YMCLower(unsigned char c){return c>='A'&&c<='Z'?(unsigned char)(c+32):c;}
static inline bool YMCLyricsContains(const unsigned char *p,size_t n,const char *pattern){
 size_t m=strlen(pattern); if(m>n)return false;
 for(size_t i=0;i<=n-m;i++){size_t j=0;while(j<m&&YMCLower(p[i+j])==(unsigned char)pattern[j])j++;if(j==m)return true;}
 return false;
}
static inline bool YMCLyricsPayloadOK(const void *raw,size_t n){
 if(!raw||!n||n>YMC_LYRICS_MAX_BYTES)return false;
 const unsigned char *p=raw;bool visible=false;
 for(size_t i=0;i<n;i++){unsigned char c=p[i];if(c<32&&c!='\t'&&c!='\n'&&c!='\r')return false;if(c>32)visible=true;}
 if(!visible)return false;
 // A broken proxy may return HTML with HTTP 200, or the host may trim its first tag.
 static const char *const denied[]={"<!doctype", "<html", "</html", "<head", "<body", "<title", "<h1", "</h1", "<pre", "</pre", "<script", "request header fields too large", "message 431", "http error 431"};
 for(size_t i=0;i<sizeof(denied)/sizeof(denied[0]);i++)if(YMCLyricsContains(p,n,denied[i]))return false;
 return true;
}
