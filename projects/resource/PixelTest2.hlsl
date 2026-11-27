// 今回追加した定数バッファ
cbuffer CBParam : register(b0)
{
    float4 baseColor;
};

// ----------------------------------------------------------
// 頂点
// ----------------------------------------------------------
// カメラ定数バッファ
cbuffer CameraConstants : register(b8)
{
    float4x4 view;
    float4x4 projection;
    float3 cameraPosW;
    float cameraNear;
    float3 cameraForwardW;
    float cameraFar;
    float4 time; // (t, dt, 1/dt, frameCount)
};

// 行列定数バッファ
cbuffer ObjectConstants : register(b9)
{
    float4x4 world;
};

// 頂点シェーダーへ入力するデータ
struct VSInput
{
    float3 pos : POSITION;
    float3 nrm : NORMAL;
    float2 uv : TEXCOORD0;
};

// 頂点シェーダーから出力するデータ＝ピクセルシェーダーに入力するデータ
struct PSInput
{
    float4 posH : SV_Position; // 頂点の座標(射影座標系)
    float3 posW : TEXCOORD0;   // ワールド座標
    half3 nrmW : TEXCOORD1;    // ワールド法線
    half2 uv : TEXCOORD2;      // UV座標
};

// 頂点シェーダー
PSInput VS(VSInput vin)
{
    PSInput Out;
    float4 p = float4(vin.pos.xyz, 1);
    p = mul(world, p); // ワールド変換
    Out.posW = p.xyz;

    p = mul(view, p);       // ビュー変換
    p = mul(projection, p); // プロジェクション変換
    Out.posH = p;

    float3x3 world3x3 = (float3x3)world;
    Out.nrmW = (half3)mul(world3x3, vin.nrm);

    Out.uv = (half2)vin.uv;

    return Out;
}

// ----------------------------------------------------------
// ピクセル
// ----------------------------------------------------------
// ライト
cbuffer LightPerFrame : register(b11)
{
    float4 ambientColor;
    float4 directionalColor;
    float3 directionW;
    uint pad;
};
struct PointLight
{
    float4 color;
    float3 positionW;
    float rangeInv;
};
struct SpotLight
{
    float4 color;
    float3 positionW;
    float rangeInv;
    float3 directionW;
    float outerCos;
};
cbuffer LightPerObject : register(b12)
{
    PointLight pointLights[8]; // 最大8個
    SpotLight spotLights[8];   // 最大8個（現状未使用）
    uint pointLightCount;
    uint spotLightCount;
    float2 _pad; // 16byte 境界合わせ
};

// テクスチャとサンプラ。4番のテクスチャスロットとサンプラスロットを使用（UNIDX_PS_SLOT_ALBEDO）
Texture2D texture0 : register(t4);
SamplerState sampler0 : register(s4);

// ピクセルシェーダー
half4 PS(PSInput In) : SV_Target0
{
    // テクスチャから色を取得
    half4 albedo = texture0.Sample(sampler0, In.uv);

// 補間で長さが崩れるので法線を正規化
half3 N = normalize(In.nrmW);
half3 V = (half3)normalize(cameraPosW - In.posW);

half3 diffAccum = (half3)ambientColor.rgb; 
half3 spec = 0;
half3 RimL = 0;
half3 L, H;
half NdotL, atten;
uint i;

// ---- ディレクショナルライト ----
L = (half3)normalize(-directionW);
H = normalize(L + V);
diffAccum += (half3)directionalColor.rgb * saturate(dot(N, L));
spec += (half3)directionalColor.rgb * pow(saturate(dot(N, H)), 100);

// ---- ポイントライト ----
[loop]
for (i = 0; i < pointLightCount; ++i)
{
    float3 toLight = pointLights[i].positionW - In.posW;
    float dist = length(toLight);

    L = (half3)(toLight / dist);
    NdotL = dot(N, L);
    atten = (half)saturate(1 - dist * pointLights[i].rangeInv);

    // ディフューズ
    diffAccum += (half3)pointLights[i].color.rgb * atten * saturate(NdotL);

    // スペキュラ（減衰も掛ける）
    H = normalize(L + V);
    spec += (half3)pointLights[i].color.rgb * atten * pow(saturate(dot(N, H)), 100);}

diffAccum = smoothstep(0.4, 0.6, diffAccum) * 0.7 + 0.3;

// リムライト
RimL += (half3)directionalColor.rgb * pow(1 - saturate(dot(N, V)), 5);

// ---- カラー合成 ----
half4 color = half4(diffAccum, 1) * albedo * (half4)baseColor;
color.rgb += spec * (half3)baseColor.rgb + RimL;



// 最終カラーを出力
return color;
}
