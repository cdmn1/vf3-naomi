#include <stdint.h>
#include "retail_hash.h"

static uint32_t rr(uint32_t x, unsigned n) { return (x >> n) | (x << (32u - n)); }

static void sha256(const uint8_t *p, uint32_t n, uint8_t out[32]) {
    static const uint32_t K[64] = {
        0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
        0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
        0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
        0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
        0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,
        0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,
        0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc2b2ae3d,0xc76c51a3,
        0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,
        0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,
        0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
    };
    uint32_t H[8] = {0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19};
    uint32_t bits = n * 8u, total = (n + 9u + 63u) & ~63u;
    for (uint32_t off = 0; off < total; off += 64u) {
        uint32_t w[64], a,b,c,d,e,f,g,h;
        uint8_t q[64];
        for (uint32_t j = 0; j < 64; ++j) {
            uint32_t x = off + j;
            q[j] = x < n ? p[x] : (x == n ? 0x80u : (x >= total - 4u ? (uint8_t)(bits >> ((total - 1u - x) * 8u)) : 0u));
        }
        for (uint32_t j = 0; j < 16; ++j)
            w[j] = ((uint32_t)q[4*j] << 24) | ((uint32_t)q[4*j+1] << 16) | ((uint32_t)q[4*j+2] << 8) | q[4*j+3];
        for (uint32_t j = 16; j < 64; ++j) {
            uint32_t x = rr(w[j-15],7) ^ rr(w[j-15],18) ^ (w[j-15] >> 3);
            uint32_t y = rr(w[j-2],17) ^ rr(w[j-2],19) ^ (w[j-2] >> 10);
            w[j] = w[j-16] + x + w[j-7] + y;
        }
        a=H[0]; b=H[1]; c=H[2]; d=H[3]; e=H[4]; f=H[5]; g=H[6]; h=H[7];
        for (uint32_t j = 0; j < 64; ++j) {
            uint32_t s1=rr(e,6)^rr(e,11)^rr(e,25), ch=(e&f)^(~e&g);
            uint32_t t1=h+s1+ch+K[j]+w[j], s0=rr(a,2)^rr(a,13)^rr(a,22);
            uint32_t maj=(a&b)^(a&c)^(b&c), t2=s0+maj;
            h=g; g=f; f=e; e=d+t1; d=c; c=b; b=a; a=t1+t2;
        }
        H[0]+=a; H[1]+=b; H[2]+=c; H[3]+=d; H[4]+=e; H[5]+=f; H[6]+=g; H[7]+=h;
    }
    for (uint32_t i = 0; i < 8; ++i) {
        out[4*i]=H[i]>>24; out[4*i+1]=H[i]>>16; out[4*i+2]=H[i]>>8; out[4*i+3]=H[i];
    }
}

int vf3_retail_hash_matches(const uint8_t *data) {
    static const uint8_t expected[32] = {
        0x37,0xf3,0x8d,0xd9,0xa4,0x7b,0x78,0x5f,0x52,0x61,0x57,0xc4,0xa1,0x67,0x4c,0xa7,
        0x53,0x22,0xf0,0xde,0x13,0x42,0xf6,0x4b,0xbf,0x33,0xc8,0x8d,0x12,0x8e,0x4b,0x32
    };
    uint8_t got[32];
    sha256(data, VF3_RETAIL_EXEC_BYTES, got);
    for (unsigned i = 0; i < 32; ++i) if (got[i] != expected[i]) return 0;
    return 1;
}
