const S={I:['....','####','....','....'],O:['##','##'],T:['.#.','###','...'],S:['.##','##.','...'],Z:['##.','.##','...'],J:['#..','###','...'],L:['..#','###','...']};
class Tetris{constructor({width=10,height=20,next}={}){Object.assign(this,{width,height,score:0,lines:0,gameOver:false});this.next=next||(()=>'IOTSZJL'[Math.floor(Math.random()*7)]);this.grid=Array.from({length:height},()=>Array(width).fill(null));this.sp()}
sp(){this.current=this.next();this.m=S[this.current].map(r=>[...r].map(c=>c=='#'));this.r=0;this.c=Math.floor((this.width-this.m.length)/2);if(!this.ok(this.m,0,this.c))this.gameOver=true}
at(m,r,c){const o=[];m.forEach((w,i)=>w.forEach((v,j)=>v&&o.push([r+i,c+j])));return o}cells(){return this.at(this.m,this.r,this.c)}
ok(m,r,c){return this.at(m,r,c).every(([y,x])=>y>=0&&y<this.height&&x>=0&&x<this.width&&this.grid[y][x]===null)}
mv(r,c){if(this.gameOver||!this.ok(this.m,this.r+r,this.c+c))return false;this.r+=r;this.c+=c;return true}
left(){return this.mv(0,-1)}right(){return this.mv(0,1)}
rotate(){if(this.gameOver)return false;const n=this.m.length,m=this.m.map((_,i)=>this.m.map((_,j)=>this.m[n-1-j][i]));for(const k of[0,-1,1,-2,2])if(this.ok(m,this.r,this.c+k)){this.m=m;this.c+=k;return true}return false}
down(){if(this.gameOver)return false;if(this.mv(1,0))return true;for(const[y,x]of this.cells())this.grid[y][x]=this.current;const k=this.grid.filter(r=>r.some(v=>v===null)),n=this.height-k.length;while(k.length<this.height)k.unshift(Array(this.width).fill(null));this.grid=k;this.lines+=n;this.score+=[0,100,300,500,800][n];this.sp();return false}
drop(){if(this.gameOver)return 0;let n=0;while(this.down())n++;return n}}
module.exports={Tetris};
