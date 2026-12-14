using System;
using System.Numerics;
using System.Collections.Generic;
using System.IO;
using SPICA.Formats.CtrH3D;
using SPICA.Formats.CtrH3D.Model;
using SPICA.Formats.CtrH3D.Model.Mesh;
using SPICA.Formats.CtrH3D.Model.Material;
using SPICA.PICA.Commands;
using SPICA.PICA.Converters;
using SPICA.Math3D;

var scene = new H3D();
var model = new H3DModel { Name = "Sunstone", WorldTransform = Matrix3x4.Identity, MeshNodesCount = 1, MeshNodesTree = new H3DPatriciaTree() };
model.MeshNodesTree.Add("Gem");
model.MeshNodesVisibility.Add(true);
model.Materials.Add(H3DMaterial.GetSimpleMaterial("Sunstone", "Crystal", null));
var v = new List<PICAVertex>();
var idx = new List<ushort>();
Vector3 Ring(int i, float radius, float height) => new(MathF.Cos(i * MathF.Tau / 6)*radius, height, MathF.Sin(i * MathF.Tau / 6)*radius);
void Face(Vector3 a, Vector3 b, Vector3 c, Vector4 color) {
 var n = Vector3.Normalize(Vector3.Cross(b-a,c-a));
 foreach(var p in new[]{a,b,c}) {
  idx.Add((ushort)v.Count);
  v.Add(new PICAVertex{Position=new Vector4(p,1), Normal=new Vector4(n,0),Color=color,TexCoord0=new Vector4(p.X+0.5f,p.Y,0,0)});
 }
}
for(int i=0; i<6; i++){
 var a=Ring(i,0.38f,0.59f); var b=Ring(i+1,0.38f,0.59f);
 var c=Ring(i,0.22f,0.83f); var d=Ring(i+1,0.22f,0.83f);
 Face(a,b,new Vector3(0,0.05f,0),new Vector4(1f,0.28f+0.12f*(i%3),0.08f,1));
 Face(a,c,b,new Vector4(1,0.65f+0.08f*(i%3),0.15f,1));
 Face(c,d,b,new Vector4(1,0.84f,0.33f,1));
 Face(c,new Vector3(0,0.94f,0),d,new Vector4(1,0.99f,0.62f,1));
}
var attributes=PICAAttribute.GetAttributes(PICAAttributeName.Position,PICAAttributeName.Normal,PICAAttributeName.Color,PICAAttributeName.TexCoord0);
bool wide = args.Length>1 && args[1]=="wide";
if(wide) {
 attributes[0] = new PICAAttribute {Name=PICAAttributeName.Position, Format=PICAAttributeFormat.Short, Elements=3, Scale=.001f};
 for(int i=72;i<300;i++) v.Add(v[i%72]);
 idx[0]=288;
}
var mesh=new H3DMesh(v,attributes,idx.ToArray());
if(wide) mesh.PositionOffset=new Vector4(1f,2f,-3f,0f);
model.AddMesh(mesh);
scene.Models.Add(model);
scene.CopyMaterials();
if(args.Length>1 && !wide) {
 var tex = new SPICA.Formats.CtrH3D.Texture.H3DTexture {Name="Flare", Width=8, Height=8, Format=(PICATextureFormat)int.Parse(args[1]), MipmapSize=1};
 var raw = new byte[tex.Format==PICATextureFormat.RGBA8?256:tex.Format==PICATextureFormat.ETC1 ? 32:64];
 for(int j=0;j<raw.Length;j++) raw[j]=(byte)((j*17+44)%256);
 if(tex.Format!=PICATextureFormat.RGBA8) for(int j=0;j<4;j++) {int o=(j+1)*(raw.Length/4);raw[o-1]=0xb1;raw[o-2]=0x66;raw[o-3]=0x38;raw[o-4]=(byte)(0x24+j);}
 tex.RawBuffer=raw; model.Materials[0].Texture0Name=tex.Name; model.Materials[0].Texture0=tex; scene.Textures.Add(tex);
}
H3D.Save(args[0],scene);
var read=H3D.Open(File.ReadAllBytes(args[0]));
Console.WriteLine(read.Models[0].Name+" "+read.Models[0].Meshes[0].GetVertices().Length);
if(args.Length>1 && !wide) File.WriteAllBytes(args[0]+".rgba",read.Textures[0].ToRGBA());
