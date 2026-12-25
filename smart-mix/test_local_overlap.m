#import "YMCLocalOverlap.h"
#import <assert.h>
#import <math.h>
#import <stdio.h>
static AVAudioPCMBuffer *Buffer(AVAudioFormat *f, AVAudioFrameCount n, float value) {
    AVAudioPCMBuffer *b=[[AVAudioPCMBuffer alloc] initWithPCMFormat:f frameCapacity:n];
    assert(b);
    b.frameLength=n;
    for (AVAudioChannelCount c=0;c<f.channelCount;c++)
        for (AVAudioFrameCount i=0;i<n;i++) b.floatChannelData[c][i]=value;
    return b;
}
int main(void) {
    @autoreleasepool {
        const double hz=48000;
        AVAudioFormat *f=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:hz channels:2];
        const AVAudioFrameCount n=2*hz;
        YMCMixPlan p={0,0,2,1,false};
        NSError *err=nil;
        AVAudioPCMBuffer *a=Buffer(f,n,1), *b=Buffer(f,n,0);
        // Same-plan variable amplitudes, monotonic dry envelope, exact endpoints.
        AVAudioPCMBuffer *m=YMCRenderLocalOverlap(a,b,p,nil,&err);
        assert(m && !err && m.frameLength==n);
        for (unsigned c=0;c<2;c++) {
            float *x=m.floatChannelData[c];
            assert(x[0]==1 && fabsf(x[n-1])<1e-6);
            for (unsigned i=1;i<n;i++) assert(x[i]<=x[i-1]+1e-6 && x[i]>=0);
        }
        // Correlated full-scale buffers never clip.
        b=Buffer(f,n,1);
        m=YMCRenderLocalOverlap(a,b,p,nil,&err);
        assert(m);
        for(unsigned c=0;c<2;c++) for(unsigned i=0;i<n;i++)
            assert(fabsf(m.floatChannelData[c][i]-1)<1e-6);
        // Opposite stereo impulses at an exact frame: no hidden dry delay.
        a=Buffer(f,n,0); b=Buffer(f,n,0);
        const unsigned k=n/2;
        b.floatChannelData[0][k]=.8; b.floatChannelData[1][k]=-.8;
        m=YMCRenderLocalOverlap(a,b,p,nil,&err);
        assert(m && m.floatChannelData[0][k]>.39 && m.floatChannelData[1][k]<-.39);
        assert(m.floatChannelData[0][k-1]==0 && m.floatChannelData[0][k+1]==0);
        assert(!YMCRenderLocalOverlap(a,b,(YMCMixPlan){0,0,2,1.05,true},nil,&err) && err.code==1);
        __block int checks=0;
        assert(!YMCRenderLocalOverlap(a,b,p,^BOOL{ return ++checks>3; },&err) && err.code==2);
        b.floatChannelData[0][0]=NAN;
        assert(!YMCRenderLocalOverlap(a,b,p,nil,&err) && err.code==1);
        // AVAudioUnitTimePitch on diagnostic 1000 Hz signal only; not music.
        // Confirm the output interval, pitch, and headroom for both rate directions.
        for (int j=0;j<2;j++) {
            double rate=j?1.05:.95;
            b=Buffer(f,(AVAudioFrameCount)(3*hz),0);
            for(unsigned c=0;c<2;c++) for(unsigned i=0;i<b.frameLength;i++)
                b.floatChannelData[c][i]=.35*sin(2*M_PI*1000*i/hz);
            m=YMCRenderLocalOverlap(a,b,(YMCMixPlan){0,0,2,rate,true},nil,&err);
            if(!m) fprintf(stderr,"AVAudioUnitTimePitch failed: %s\n",err.description.UTF8String);
            assert(m && m.frameLength==n && !err);
            const float *x=m.floatChannelData[0];
            unsigned lo=hz,hi=1.5*hz,crossings=0; double energy=0;
            for(unsigned i=1;i<n;i++) assert(isfinite(x[i]) && fabsf(x[i])<=1.000001);
            for(unsigned i=lo;i<hi;i++) {
                if(x[i-1]<=0 && x[i]>0) crossings++;
                energy+=x[i]*x[i];
            }
            double frequency=crossings*hz/(hi-lo);
            printf("rate %.2f output %u frames, %.1f Hz, RMS %.3f\n",rate,n,frequency,sqrt(energy/(hi-lo)));
            assert(fabs(frequency-1000)<22 && sqrt(energy/(hi-lo))>.04);
        }
        // Guarded renderer: flat tone has no reliable onset pattern, so it must
        // reject rather than presenting the unverified tempo adjustment as aligned.
        YMCMixAlignment measured;
        assert(!YMCRenderVerifiedLocalOverlap(a,b,(YMCMixPlan){0,0,2,1.05,true},nil,&measured,&err) && err.code==5);
        // Real AVAudioUnitTimePitch transient measurement, using diagnostic bursts only.
        // A safe rejection is an explicitly supported outcome on a given OS/audio unit.
        for(int j=0;j<2;j++){
            double rate=j?1.05:.95;
            b=Buffer(f,(AVAudioFrameCount)(3*hz),0);
            double times[]={.33,.68,1.11,1.54,1.84,2.2};
            for(unsigned k=0;k<6;k++){
                unsigned start=(unsigned)(times[k]*hz);
                for(unsigned q=0;q<480;q++) {
                    float sample=(float)(.7*sin(2*M_PI*1500*q/hz)*exp(-(double)q/90.0));
                    b.floatChannelData[0][start+q]=sample;
                    b.floatChannelData[1][start+q]=-sample;
                }
            }
            m=YMCRenderVerifiedLocalOverlap(a,b,(YMCMixPlan){0,0,2,rate,true},nil,&measured,&err);
            printf("guarded rate %.2f %s delay %.0fms correlation %.3f margin %.3f peaks %u max deviation %.0fms error %ld\n",
                   rate,m?"accepted":"rejected",measured.delay*1000,measured.correlation,measured.margin,
                   measured.peakCount,measured.maxDeviation*1000,(long)err.code);
            if(m)assert(m.frameLength==n&&!err&&measured.usable&&fabs(measured.delay)<=.02);
            else assert(err.code==5);
        }
        puts("offline overlap: exact dry timing, gain endpoints, headroom, cancellation and pitch checks passed");
    }
}
